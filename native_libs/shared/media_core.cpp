#include "media_core.h"

#include <mkvmuxer/mkvmuxer.h>
#include <mkvmuxer/mkvwriter.h>
#include <mkvparser/mkvparser.h>
#include <mkvparser/mkvreader.h>
#include <ogg/ogg.h>
#include <opus/opus.h>
#include <vorbis/vorbisenc.h>
#include <vorbis/vorbisfile.h>
#include <vpx/vp8cx.h>
#include <vpx/vp8dx.h>
#include <vpx/vpx_decoder.h>
#include <vpx/vpx_encoder.h>

#include <algorithm>
#include <cctype>
#include <cerrno>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <memory>
#include <string>
#include <thread>
#include <utility>
#include <vector>

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

namespace
{

  using mkvparser::Block;
  using mkvparser::BlockEntry;
  using mkvparser::MkvReader;
  using mkvparser::Segment;
  using mkvparser::Track;

  constexpr int kOpusSampleRate = 48000;
  constexpr int kOpusFrameSamples = 960;      // 20 ms
  constexpr int kOpusMaxPacketSamples = 5760; // 120 ms
  constexpr int kOpusMaxFrameBytes = 8192;
  constexpr uint64_t kOpusSeekPreRollNs = 80000000; // 80 ms

  struct EncodedFrame
  {
    std::vector<uint8_t> data;
    uint64_t timestamp_ns = 0;
    bool is_key = false;
    bool is_video = false;
  };

  int32_t Fail(int32_t *detail, int32_t status, int32_t code)
  {
    if (detail)
    {
      *detail = code;
    }
    return status;
  }

  std::string LowercaseExtension(const char *path)
  {
    if (!path)
    {
      return std::string();
    }
    const std::string value(path);
    const size_t separator = value.find_last_of("/\\");
    const size_t dot = value.find_last_of('.');
    if (dot == std::string::npos ||
        (separator != std::string::npos && dot < separator))
    {
      return std::string();
    }
    std::string extension = value.substr(dot + 1);
    std::transform(extension.begin(), extension.end(), extension.begin(),
                   [](unsigned char c)
                   { return static_cast<char>(std::tolower(c)); });
    return extension;
  }

  FILE *OpenUtf8(const char *path, const char *mode)
  {
#ifdef _WIN32
    if (!path)
    {
      return nullptr;
    }
    int wideLength = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path, -1,
                                         nullptr, 0);
    if (wideLength <= 0)
    {
      return nullptr;
    }
    std::wstring widePath(static_cast<size_t>(wideLength), L'\0');
    if (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path, -1,
                            widePath.data(), wideLength) <= 0)
    {
      return nullptr;
    }
    if (!widePath.empty() && widePath.back() == L'\0')
    {
      widePath.pop_back();
    }
    std::wstring wideMode;
    for (const char *c = mode; c && *c; ++c)
    {
      wideMode.push_back(static_cast<wchar_t>(*c));
    }
    return _wfopen(widePath.c_str(), wideMode.c_str());
#else
    return fopen(path, mode);
#endif
  }

  int RemoveUtf8(const char *path)
  {
#ifdef _WIN32
    if (!path)
    {
      return -1;
    }
    int wideLength = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path, -1,
                                         nullptr, 0);
    if (wideLength <= 0)
    {
      return -1;
    }
    std::wstring widePath(static_cast<size_t>(wideLength), L'\0');
    if (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path, -1,
                            widePath.data(), wideLength) <= 0)
    {
      return -1;
    }
    if (!widePath.empty() && widePath.back() == L'\0')
    {
      widePath.pop_back();
    }
    return _wremove(widePath.c_str());
#else
    return path ? std::remove(path) : -1;
#endif
  }

  unsigned int EncoderThreadCount()
  {
    unsigned int threads = std::thread::hardware_concurrency();
    if (threads == 0)
    {
      threads = 1;
    }
    return std::min(threads, 8u);
  }

  int TargetVideoKbps(int width, int height, double fps, uint32_t quality)
  {
    if (quality == 0)
    {
      quality = 85;
    }
    if (quality > 100)
    {
      quality = 100;
    }
    if (fps <= 1.0)
    {
      fps = 30.0;
    }

    const double pixels = std::max(1.0, static_cast<double>(width) *
                                            static_cast<double>(height));
    const double qualityNorm = static_cast<double>(quality) / 85.0;
    const double fpsScale = fps / 30.0;
    const double bitsPerSecond =
        pixels * fpsScale * 0.12 * std::pow(qualityNorm, 1.4);
    const double clamped =
        std::clamp(bitsPerSecond, 250000.0, 50000000.0);
    return static_cast<int>(std::llround(clamped / 1000.0));
  }

  int TargetAudioKbps(uint32_t quality)
  {
    if (quality == 0)
    {
      quality = 85;
    }
    if (quality > 100)
    {
      quality = 100;
    }
    return std::clamp(static_cast<int>(std::lround(quality * 1.5)), 32, 256);
  }

  bool ReadFrame(MkvReader &reader, const Block::Frame &frame,
                 std::vector<uint8_t> &buffer)
  {
    if (frame.len < 0)
    {
      return false;
    }
    buffer.resize(static_cast<size_t>(frame.len));
    if (frame.len == 0)
    {
      return true;
    }
    return frame.Read(&reader, buffer.data()) == 0;
  }

  class Vp9Encoder
  {
  public:
    ~Vp9Encoder() { Reset(); }

    int32_t Encode(const vpx_image_t *image, int64_t timestamp_ns,
                   int64_t frame_duration_ns, uint32_t quality,
                   std::vector<EncodedFrame> &frames, int32_t *detail)
    {
      if (!image)
      {
        return Fail(detail, MEDIA_CORE_ERR_VIDEO, 0);
      }

      const int32_t initStatus = EnsureInitialized(
          static_cast<int>(image->d_w), static_cast<int>(image->d_h),
          frame_duration_ns, quality, detail);
      if (initStatus != MEDIA_CORE_OK)
      {
        return initStatus;
      }

      int64_t pts_us = timestamp_ns / 1000;
      if (pts_us <= last_input_pts_us_)
      {
        pts_us = last_input_pts_us_ + 1;
      }
      last_input_pts_us_ = pts_us;

      const unsigned long duration_us =
          static_cast<unsigned long>(std::max<int64_t>(1, frame_duration_ns / 1000));
      const vpx_codec_err_t result = vpx_codec_encode(
          &context_, image, static_cast<vpx_codec_pts_t>(pts_us), duration_us,
          0, VPX_DL_GOOD_QUALITY);
      if (result != VPX_CODEC_OK)
      {
        return Fail(detail, MEDIA_CORE_ERR_VIDEO, static_cast<int32_t>(result));
      }
      return Drain(frames, detail);
    }

    int32_t Flush(std::vector<EncodedFrame> &frames, int32_t *detail)
    {
      if (!ready_)
      {
        return MEDIA_CORE_OK;
      }

      const unsigned long duration_us = static_cast<unsigned long>(
          std::max<int64_t>(1, frame_duration_ns_ / 1000));
      for (;;)
      {
        const size_t before = frames.size();
        const int64_t pts_us = last_input_pts_us_ + 1;
        last_input_pts_us_ = pts_us;
        const vpx_codec_err_t result = vpx_codec_encode(
            &context_, nullptr, static_cast<vpx_codec_pts_t>(pts_us),
            duration_us, 0, VPX_DL_GOOD_QUALITY);
        if (result != VPX_CODEC_OK)
        {
          return Fail(detail, MEDIA_CORE_ERR_VIDEO, static_cast<int32_t>(result));
        }
        const int32_t drainStatus = Drain(frames, detail);
        if (drainStatus != MEDIA_CORE_OK)
        {
          return drainStatus;
        }
        if (frames.size() == before)
        {
          break;
        }
      }
      return MEDIA_CORE_OK;
    }

  private:
    void Reset()
    {
      if (ready_)
      {
        vpx_codec_destroy(&context_);
        ready_ = false;
      }
      width_ = 0;
      height_ = 0;
      target_kbps_ = 0;
    }

    int32_t EnsureInitialized(int width, int height, int64_t frame_duration_ns,
                              uint32_t quality, int32_t *detail)
    {
      if (ready_)
      {
        if (width != width_ || height != height_)
        {
          return Fail(detail, MEDIA_CORE_ERR_VIDEO, 0);
        }
        return MEDIA_CORE_OK;
      }
      if (width <= 0 || height <= 0)
      {
        return Fail(detail, MEDIA_CORE_ERR_VIDEO, 0);
      }

      width_ = width;
      height_ = height;
      frame_duration_ns_ = std::max<int64_t>(1, frame_duration_ns);
      target_kbps_ =
          TargetVideoKbps(width, height, 1e9 / static_cast<double>(frame_duration_ns_),
                          quality);

      vpx_codec_enc_cfg_t config;
      if (vpx_codec_enc_config_default(vpx_codec_vp9_cx(), &config, 0) !=
          VPX_CODEC_OK)
      {
        return Fail(detail, MEDIA_CORE_ERR_VIDEO, 0);
      }

      config.g_w = static_cast<unsigned int>(width);
      config.g_h = static_cast<unsigned int>(height);
      config.g_timebase.num = 1;
      config.g_timebase.den = 1000000; // microseconds
      config.g_lag_in_frames = 0;
      config.g_threads = EncoderThreadCount();
      config.g_profile = 0;
      config.g_bit_depth = VPX_BITS_8;
      config.g_input_bit_depth = 8;
      config.g_pass = VPX_RC_ONE_PASS;
      config.g_error_resilient = 0;
      config.rc_end_usage = VPX_CBR;
      config.rc_target_bitrate = static_cast<unsigned int>(target_kbps_);
      config.rc_min_quantizer = 0;
      config.rc_max_quantizer = 63;

      const vpx_codec_err_t result = vpx_codec_enc_init(
          &context_, vpx_codec_vp9_cx(), &config, 0);
      if (result != VPX_CODEC_OK)
      {
        return Fail(detail, MEDIA_CORE_ERR_VIDEO, static_cast<int32_t>(result));
      }
      ready_ = true;

      // Best effort tuning; failures are non-fatal.
      vpx_codec_control(&context_, VP8E_SET_CPUUSED, 2);
      vpx_codec_control(&context_, VP9E_SET_ROW_MT, 1);
      return MEDIA_CORE_OK;
    }

    int32_t Drain(std::vector<EncodedFrame> &frames, int32_t *detail)
    {
      vpx_codec_iter_t iterator = nullptr;
      while (const vpx_codec_cx_pkt_t *packet =
                 vpx_codec_get_cx_data(&context_, &iterator))
      {
        if (packet->kind != VPX_CODEC_CX_FRAME_PKT)
        {
          continue;
        }

        EncodedFrame frame;
        const uint8_t *begin =
            static_cast<const uint8_t *>(packet->data.frame.buf);
        frame.data.assign(begin, begin + packet->data.frame.sz);
        frame.is_video = true;
        frame.is_key =
            (packet->data.frame.flags & VPX_FRAME_IS_KEY) != 0;

        int64_t timestamp_ns =
            static_cast<int64_t>(packet->data.frame.pts) * 1000;
        if (timestamp_ns <= last_output_ts_ns_)
        {
          timestamp_ns = last_output_ts_ns_ + 1;
        }
        last_output_ts_ns_ = timestamp_ns;
        frame.timestamp_ns =
            static_cast<uint64_t>(std::max<int64_t>(0, timestamp_ns));
        frames.push_back(std::move(frame));
      }
      (void)detail;
      return MEDIA_CORE_OK;
    }

    vpx_codec_ctx_t context_{};
    bool ready_ = false;
    int width_ = 0;
    int height_ = 0;
    int64_t frame_duration_ns_ = 33333333;
    int64_t last_input_pts_us_ = -1;
    int64_t last_output_ts_ns_ = -1;
    int target_kbps_ = 0;
  };

  struct OpusDecoderDeleter
  {
    void operator()(OpusDecoder *decoder) const
    {
      if (decoder)
      {
        opus_decoder_destroy(decoder);
      }
    }
  };

  struct OpusEncoderDeleter
  {
    void operator()(OpusEncoder *encoder) const
    {
      if (encoder)
      {
        opus_encoder_destroy(encoder);
      }
    }
  };

  using OpusDecoderPtr = std::unique_ptr<OpusDecoder, OpusDecoderDeleter>;
  using OpusEncoderPtr = std::unique_ptr<OpusEncoder, OpusEncoderDeleter>;

  class OpusAudioEncoder
  {
  public:
    int32_t Initialize(int channels, uint32_t quality, int32_t *detail)
    {
      channels_ = channels;
      int error = OPUS_OK;
      decoder_.reset(opus_decoder_create(kOpusSampleRate, channels_, &error));
      if (!decoder_ || error != OPUS_OK)
      {
        return Fail(detail, MEDIA_CORE_ERR_AUDIO, error);
      }

      encoder_.reset(opus_encoder_create(kOpusSampleRate, channels_,
                                         OPUS_APPLICATION_AUDIO, &error));
      if (!encoder_ || error != OPUS_OK)
      {
        return Fail(detail, MEDIA_CORE_ERR_AUDIO, error);
      }

      opus_encoder_ctl(encoder_.get(),
                       OPUS_SET_BITRATE(TargetAudioKbps(quality) * 1000));
      opus_encoder_ctl(encoder_.get(), OPUS_SET_COMPLEXITY(9));

      int lookahead = 0;
      if (opus_encoder_ctl(encoder_.get(), OPUS_GET_LOOKAHEAD(&lookahead)) ==
          OPUS_OK)
      {
        lookahead_ = lookahead;
      }
      return MEDIA_CORE_OK;
    }

    int32_t PushPacket(const uint8_t *data, size_t size,
                       std::vector<EncodedFrame> &frames, int32_t *detail)
    {
      if (!decoder_ || !encoder_)
      {
        return Fail(detail, MEDIA_CORE_ERR_AUDIO, 0);
      }
      if (!data || size == 0)
      {
        return MEDIA_CORE_OK;
      }

      std::vector<opus_int16> pcm(
          static_cast<size_t>(kOpusMaxPacketSamples) * channels_);
      const int samples = opus_decode(
          decoder_.get(), data, static_cast<opus_int32>(size), pcm.data(),
          kOpusMaxPacketSamples, 0);
      if (samples < 0)
      {
        return Fail(detail, MEDIA_CORE_ERR_AUDIO, samples);
      }
      if (samples == 0)
      {
        return MEDIA_CORE_OK;
      }

      pending_.insert(pending_.end(), pcm.begin(),
                      pcm.begin() + static_cast<size_t>(samples) * channels_);

      const size_t frameValues =
          static_cast<size_t>(kOpusFrameSamples) * channels_;
      while (pending_.size() >= frameValues)
      {
        const int32_t status = EncodeFrame(pending_.data(), frames, detail);
        if (status != MEDIA_CORE_OK)
        {
          return status;
        }
        pending_.erase(pending_.begin(), pending_.begin() + frameValues);
      }
      return MEDIA_CORE_OK;
    }

    int32_t Flush(std::vector<EncodedFrame> &frames, int32_t *detail)
    {
      if (pending_.empty())
      {
        return MEDIA_CORE_OK;
      }
      const size_t frameValues =
          static_cast<size_t>(kOpusFrameSamples) * channels_;
      pending_.resize(frameValues, 0);
      const int32_t status = EncodeFrame(pending_.data(), frames, detail);
      pending_.clear();
      return status;
    }

    int channels() const { return channels_; }
    int lookahead() const { return lookahead_; }

  private:
    int32_t EncodeFrame(const opus_int16 *pcm,
                        std::vector<EncodedFrame> &frames, int32_t *detail)
    {
      std::vector<uint8_t> buffer(kOpusMaxFrameBytes);
      const int bytes = opus_encode(
          encoder_.get(), pcm, kOpusFrameSamples, buffer.data(),
          static_cast<opus_int32>(buffer.size()));
      if (bytes < 0)
      {
        return Fail(detail, MEDIA_CORE_ERR_AUDIO, bytes);
      }

      EncodedFrame frame;
      frame.data.assign(buffer.begin(), buffer.begin() + bytes);
      frame.is_video = false;
      frame.is_key = true;
      frame.timestamp_ns = static_cast<uint64_t>(
          (static_cast<uint64_t>(encoded_samples_) * 1000000000ULL) /
          kOpusSampleRate);
      encoded_samples_ += kOpusFrameSamples;
      frames.push_back(std::move(frame));
      return MEDIA_CORE_OK;
    }

    int channels_ = 2;
    int lookahead_ = 0;
    int64_t encoded_samples_ = 0;
    std::vector<opus_int16> pending_;
    OpusDecoderPtr decoder_;
    OpusEncoderPtr encoder_;
  };

  int64_t VideoFrameDurationNs(const mkvparser::VideoTrack *track)
  {
    const unsigned long long defaultDuration = track->GetDefaultDuration();
    if (defaultDuration > 0)
    {
      return static_cast<int64_t>(defaultDuration);
    }

    double fps = track->GetFrameRate();
    if (!(fps > 1.0))
    {
      fps = 30.0;
    }
    return static_cast<int64_t>(std::llround(1e9 / fps));
  }

  int32_t EncodeVideoTrack(MkvReader &reader,
                           const mkvparser::VideoTrack *track,
                           uint32_t quality,
                           std::vector<EncodedFrame> &frames,
                           int64_t &frame_duration_ns, int32_t *detail)
  {
    frame_duration_ns = VideoFrameDurationNs(track);

    vpx_codec_dec_cfg_t config{};
    config.threads = 1;
    config.w = 0;
    config.h = 0;
    vpx_codec_ctx_t decoder{};
    vpx_codec_err_t result =
        vpx_codec_dec_init(&decoder, vpx_codec_vp9_dx(), &config, 0);
    if (result != VPX_CODEC_OK)
    {
      return Fail(detail, MEDIA_CORE_ERR_VIDEO, static_cast<int32_t>(result));
    }

    Vp9Encoder encoder;
    bool seenKeyFrame = false;

    const BlockEntry *entry = nullptr;
    long status = track->GetFirst(entry);
    if (status < 0)
    {
      vpx_codec_destroy(&decoder);
      return Fail(detail, MEDIA_CORE_ERR_DEMUX, static_cast<int32_t>(status));
    }

    while (status == 0 && entry && !entry->EOS())
    {
      const Block *block = entry->GetBlock();
      if (!block)
      {
        break;
      }

      int64_t blockTimeNs = block->GetTime(entry->GetCluster());
      if (blockTimeNs < 0)
      {
        blockTimeNs = 0;
      }
      const bool blockIsKey = block->IsKey();
      const int frameCount = block->GetFrameCount();

      for (int index = 0; index < frameCount; ++index)
      {
        const Block::Frame &frame = block->GetFrame(index);
        std::vector<uint8_t> buffer;
        if (!ReadFrame(reader, frame, buffer))
        {
          vpx_codec_destroy(&decoder);
          return Fail(detail, MEDIA_CORE_ERR_DEMUX, 0);
        }
        if (buffer.empty())
        {
          continue;
        }

        if (!seenKeyFrame)
        {
          if (!blockIsKey)
          {
            continue;
          }
          seenKeyFrame = true;
        }

        result = vpx_codec_decode(&decoder, buffer.data(),
                                  static_cast<unsigned int>(buffer.size()),
                                  nullptr, 0);
        if (result != VPX_CODEC_OK)
        {
          vpx_codec_destroy(&decoder);
          return Fail(detail, MEDIA_CORE_ERR_PIPELINE,
                      static_cast<int32_t>(result));
        }

        const int64_t timestampNs =
            blockTimeNs + static_cast<int64_t>(index) * frame_duration_ns;

        vpx_codec_iter_t iterator = nullptr;
        while (const vpx_image_t *image =
                   vpx_codec_get_frame(&decoder, &iterator))
        {
          const int32_t encodeStatus =
              encoder.Encode(image, timestampNs, frame_duration_ns, quality,
                             frames, detail);
          if (encodeStatus != MEDIA_CORE_OK)
          {
            vpx_codec_destroy(&decoder);
            return encodeStatus;
          }
        }
      }

      const BlockEntry *next = nullptr;
      status = track->GetNext(entry, next);
      entry = next;
    }

    vpx_codec_destroy(&decoder);
    if (status < 0)
    {
      return Fail(detail, MEDIA_CORE_ERR_DEMUX, static_cast<int32_t>(status));
    }
    if (!seenKeyFrame)
    {
      return Fail(detail, MEDIA_CORE_ERR_PIPELINE, 0);
    }
    return encoder.Flush(frames, detail);
  }

  int32_t EncodeAudioTrack(MkvReader &reader,
                           const mkvparser::AudioTrack *track,
                           uint32_t quality,
                           std::vector<EncodedFrame> &frames,
                           int &channels_out, int &lookahead_out,
                           int32_t *detail)
  {
    long long trackChannels = track->GetChannels();
    if (trackChannels == 0)
    {
      trackChannels = 2;
    }
    if (trackChannels != 1 && trackChannels != 2)
    {
      return Fail(detail, MEDIA_CORE_ERR_UNSUPPORTED_CODEC, 0);
    }

    OpusAudioEncoder encoder;
    int32_t status = encoder.Initialize(static_cast<int>(trackChannels), quality,
                                        detail);
    if (status != MEDIA_CORE_OK)
    {
      return status;
    }

    const BlockEntry *entry = nullptr;
    long result = track->GetFirst(entry);
    if (result < 0)
    {
      return Fail(detail, MEDIA_CORE_ERR_DEMUX, static_cast<int32_t>(result));
    }

    while (result == 0 && entry && !entry->EOS())
    {
      const Block *block = entry->GetBlock();
      if (!block)
      {
        break;
      }

      const int frameCount = block->GetFrameCount();
      for (int index = 0; index < frameCount; ++index)
      {
        const Block::Frame &frame = block->GetFrame(index);
        std::vector<uint8_t> buffer;
        if (!ReadFrame(reader, frame, buffer))
        {
          return Fail(detail, MEDIA_CORE_ERR_DEMUX, 0);
        }
        status = encoder.PushPacket(buffer.data(), buffer.size(), frames, detail);
        if (status != MEDIA_CORE_OK)
        {
          return status;
        }
      }

      const BlockEntry *next = nullptr;
      result = track->GetNext(entry, next);
      entry = next;
    }

    if (result < 0)
    {
      return Fail(detail, MEDIA_CORE_ERR_DEMUX, static_cast<int32_t>(result));
    }

    status = encoder.Flush(frames, detail);
    if (status != MEDIA_CORE_OK)
    {
      return status;
    }

    channels_out = encoder.channels();
    lookahead_out = encoder.lookahead();
    return MEDIA_CORE_OK;
  }

  void BuildOpusHead(int channels, int lookahead, uint8_t out[19])
  {
    std::memcpy(out, "OpusHead", 8);
    out[8] = 1;
    out[9] = static_cast<uint8_t>(channels);
    out[10] = static_cast<uint8_t>(lookahead & 0xFF);
    out[11] = static_cast<uint8_t>((lookahead >> 8) & 0xFF);

    const uint32_t rate = static_cast<uint32_t>(kOpusSampleRate);
    out[12] = static_cast<uint8_t>(rate & 0xFF);
    out[13] = static_cast<uint8_t>((rate >> 8) & 0xFF);
    out[14] = static_cast<uint8_t>((rate >> 16) & 0xFF);
    out[15] = static_cast<uint8_t>((rate >> 24) & 0xFF);

    out[16] = 0;
    out[17] = 0;
    out[18] = 0;
  }

  int32_t MuxWebm(const char *outputPath, bool hasVideo, int videoWidth,
                  int videoHeight, int64_t videoFrameDurationNs, bool hasAudio,
                  int audioChannels, int audioLookahead,
                  std::vector<EncodedFrame> &frames, int32_t *detail)
  {
    FILE *file = OpenUtf8(outputPath, "wb");
    if (!file)
    {
      return Fail(detail, MEDIA_CORE_ERR_IO, errno);
    }
    std::unique_ptr<FILE, int (*)(FILE *)> fileGuard(file, &fclose);

    mkvmuxer::MkvWriter writer(file);
    mkvmuxer::Segment segment;
    if (!segment.Init(&writer))
    {
      return Fail(detail, MEDIA_CORE_ERR_MUXER, 0);
    }
    segment.set_mode(mkvmuxer::Segment::kFile);
    segment.set_estimate_file_duration(true);
    segment.GetSegmentInfo()->set_writing_app("media_asset_optimizer");

    uint64_t videoTrackNumber = 0;
    if (hasVideo)
    {
      videoTrackNumber =
          segment.AddVideoTrack(videoWidth, videoHeight, 0);
      if (videoTrackNumber == 0)
      {
        return Fail(detail, MEDIA_CORE_ERR_MUXER, 0);
      }
      mkvmuxer::Track *track = segment.GetTrackByNumber(videoTrackNumber);
      if (!track)
      {
        return Fail(detail, MEDIA_CORE_ERR_MUXER, 0);
      }
      track->set_codec_id("V_VP9");
      track->set_default_duration(
          static_cast<uint64_t>(std::max<int64_t>(1, videoFrameDurationNs)));
      segment.CuesTrack(videoTrackNumber);
    }

    uint64_t audioTrackNumber = 0;
    if (hasAudio)
    {
      audioTrackNumber = segment.AddAudioTrack(kOpusSampleRate, audioChannels, 0);
      if (audioTrackNumber == 0)
      {
        return Fail(detail, MEDIA_CORE_ERR_MUXER, 0);
      }
      mkvmuxer::Track *track = segment.GetTrackByNumber(audioTrackNumber);
      if (!track)
      {
        return Fail(detail, MEDIA_CORE_ERR_MUXER, 0);
      }
      track->set_codec_id("A_OPUS");
      track->set_default_duration(20000000); // 20 ms
      track->set_codec_delay(static_cast<uint64_t>(
          (static_cast<int64_t>(audioLookahead) * 1000000000LL) /
          kOpusSampleRate));
      track->set_seek_pre_roll(kOpusSeekPreRollNs);

      uint8_t opusHead[19];
      BuildOpusHead(audioChannels, audioLookahead, opusHead);
      if (!track->SetCodecPrivate(opusHead, sizeof(opusHead)))
      {
        return Fail(detail, MEDIA_CORE_ERR_MUXER, 0);
      }
    }

    std::stable_sort(frames.begin(), frames.end(),
                     [](const EncodedFrame &a, const EncodedFrame &b)
                     {
                       return a.timestamp_ns < b.timestamp_ns;
                     });

    for (const EncodedFrame &frame : frames)
    {
      const uint64_t trackNumber =
          frame.is_video ? videoTrackNumber : audioTrackNumber;
      if (trackNumber == 0 || frame.data.empty())
      {
        continue;
      }
      if (!segment.AddFrame(frame.data.data(),
                            static_cast<uint64_t>(frame.data.size()),
                            trackNumber, frame.timestamp_ns, frame.is_key))
      {
        return Fail(detail, MEDIA_CORE_ERR_MUXER, 0);
      }
    }

    if (!segment.Finalize())
    {
      return Fail(detail, MEDIA_CORE_ERR_MUXER, 0);
    }
    return MEDIA_CORE_OK;
  }

  int32_t Run(const char *inputPath, const char *outputPath, uint32_t quality,
              int32_t *detail)
  {
    if (detail)
    {
      *detail = 0;
    }

    const std::string outputExtension = LowercaseExtension(outputPath);
    if (outputExtension != "webm")
    {
      return Fail(detail, MEDIA_CORE_ERR_UNSUPPORTED_CONTAINER, 0);
    }

    FILE *inputFile = OpenUtf8(inputPath, "rb");
    if (!inputFile)
    {
      return Fail(detail, MEDIA_CORE_ERR_IO, errno);
    }
    std::unique_ptr<FILE, int (*)(FILE *)> inputGuard(inputFile, &fclose);

    MkvReader reader(inputFile);

    mkvparser::EBMLHeader header;
    long long position = 0;
    long long result = header.Parse(&reader, position);
    if (result < 0)
    {
      return Fail(detail, MEDIA_CORE_ERR_DEMUX, static_cast<int32_t>(result));
    }

    Segment *rawSegment = nullptr;
    result = Segment::CreateInstance(&reader, position, rawSegment);
    if (result != 0 || !rawSegment)
    {
      return Fail(detail, MEDIA_CORE_ERR_DEMUX, static_cast<int32_t>(result));
    }
    std::unique_ptr<Segment> segment(rawSegment);

    result = segment->Load();
    if (result < 0)
    {
      return Fail(detail, MEDIA_CORE_ERR_DEMUX, static_cast<int32_t>(result));
    }

    const mkvparser::Tracks *tracks = segment->GetTracks();
    if (!tracks)
    {
      return Fail(detail, MEDIA_CORE_ERR_DEMUX, 0);
    }

    const mkvparser::VideoTrack *videoTrack = nullptr;
    const mkvparser::AudioTrack *audioTrack = nullptr;
    bool sawUnsupportedVideo = false;
    bool sawUnsupportedAudio = false;

    const unsigned long trackCount = tracks->GetTracksCount();
    for (unsigned long index = 0; index < trackCount; ++index)
    {
      const Track *track = tracks->GetTrackByIndex(index);
      if (!track)
      {
        continue;
      }
      const long type = track->GetType();
      const char *codecId = track->GetCodecId();

      if (type == Track::kVideo && !videoTrack)
      {
        if (codecId && std::strcmp(codecId, "V_VP9") == 0)
        {
          videoTrack = static_cast<const mkvparser::VideoTrack *>(track);
        }
        else
        {
          sawUnsupportedVideo = true;
        }
      }
      else if (type == Track::kAudio && !audioTrack)
      {
        if (codecId && std::strcmp(codecId, "A_OPUS") == 0)
        {
          audioTrack = static_cast<const mkvparser::AudioTrack *>(track);
        }
        else
        {
          sawUnsupportedAudio = true;
        }
      }
    }

    if (!videoTrack && !audioTrack)
    {
      return Fail(detail, MEDIA_CORE_ERR_UNSUPPORTED_CODEC, 0);
    }
    if (sawUnsupportedVideo || sawUnsupportedAudio)
    {
      return Fail(detail, MEDIA_CORE_ERR_UNSUPPORTED_CODEC, 0);
    }

    std::vector<EncodedFrame> frames;
    int64_t videoFrameDurationNs = 33333333;
    int audioChannels = 2;
    int audioLookahead = 0;

    if (videoTrack)
    {
      const int32_t status = EncodeVideoTrack(
          reader, videoTrack, quality, frames, videoFrameDurationNs, detail);
      if (status != MEDIA_CORE_OK)
      {
        return status;
      }
    }

    if (audioTrack)
    {
      const int32_t status =
          EncodeAudioTrack(reader, audioTrack, quality, frames, audioChannels,
                           audioLookahead, detail);
      if (status != MEDIA_CORE_OK)
      {
        return status;
      }
    }

    if (frames.empty())
    {
      return Fail(detail, MEDIA_CORE_ERR_PIPELINE, 0);
    }

    const int videoWidth =
        videoTrack ? static_cast<int>(videoTrack->GetWidth()) : 0;
    const int videoHeight =
        videoTrack ? static_cast<int>(videoTrack->GetHeight()) : 0;

    const int32_t status =
        MuxWebm(outputPath, videoTrack != nullptr, videoWidth, videoHeight,
                videoFrameDurationNs, audioTrack != nullptr, audioChannels,
                audioLookahead, frames, detail);
    if (status != MEDIA_CORE_OK)
    {
      RemoveUtf8(outputPath);
      return status;
    }

    return MEDIA_CORE_OK;
  }

  // ---------------------------------------------------------------------------
  // Ogg Vorbis
  // ---------------------------------------------------------------------------

  constexpr int kOggReadFrames = 4096;

  size_t OggReadCallback(void *ptr, size_t size, size_t count,
                         void *datasource)
  {
    return fread(ptr, size, count, static_cast<FILE *>(datasource));
  }

  int OggSeekCallback(void *datasource, ogg_int64_t offset, int whence)
  {
#ifdef _WIN32
    return _fseeki64(static_cast<FILE *>(datasource), offset, whence);
#else
    return fseeko(static_cast<FILE *>(datasource),
                  static_cast<off_t>(offset), whence);
#endif
  }

  int OggCloseCallback(void *datasource)
  {
    return fclose(static_cast<FILE *>(datasource));
  }

  long OggTellCallback(void *datasource)
  {
#ifdef _WIN32
    return static_cast<long>(_ftelli64(static_cast<FILE *>(datasource)));
#else
    return static_cast<long>(ftello(static_cast<FILE *>(datasource)));
#endif
  }

  struct OggVorbisContext
  {
    OggVorbis_File file{};
    bool fileOpen = false;
    vorbis_info info{};
    bool infoInit = false;
    vorbis_comment comment{};
    bool commentInit = false;
    vorbis_dsp_state dsp{};
    bool dspInit = false;
    vorbis_block block{};
    bool blockInit = false;
    ogg_stream_state stream{};
    bool streamInit = false;

    ~OggVorbisContext()
    {
      if (streamInit)
      {
        ogg_stream_clear(&stream);
      }
      if (blockInit)
      {
        vorbis_block_clear(&block);
      }
      if (dspInit)
      {
        vorbis_dsp_clear(&dsp);
      }
      if (commentInit)
      {
        vorbis_comment_clear(&comment);
      }
      if (infoInit)
      {
        vorbis_info_clear(&info);
      }
      if (fileOpen)
      {
        ov_clear(&file);
      }
    }
  };

  int32_t WriteOggPage(FILE *output, ogg_page &page)
  {
    if (page.header_len > 0 &&
        fwrite(page.header, 1, static_cast<size_t>(page.header_len), output) !=
            static_cast<size_t>(page.header_len))
    {
      return -1;
    }
    if (page.body_len > 0 &&
        fwrite(page.body, 1, static_cast<size_t>(page.body_len), output) !=
            static_cast<size_t>(page.body_len))
    {
      return -1;
    }
    return 0;
  }

  int32_t DrainOggEncoder(OggVorbisContext &context, FILE *output,
                          int32_t *detail)
  {
    ogg_packet packet;
    ogg_page page;
    for (;;)
    {
      const int blockResult =
          vorbis_analysis_blockout(&context.dsp, &context.block);
      if (blockResult < 0)
      {
        return Fail(detail, MEDIA_CORE_ERR_AUDIO, blockResult);
      }
      if (blockResult == 0)
      {
        break;
      }
      if (vorbis_analysis(&context.block, nullptr) != 0 ||
          vorbis_bitrate_addblock(&context.block) != 0)
      {
        return Fail(detail, MEDIA_CORE_ERR_AUDIO, 0);
      }

      for (;;)
      {
        const int packetResult =
            vorbis_bitrate_flushpacket(&context.dsp, &packet);
        if (packetResult < 0)
        {
          return Fail(detail, MEDIA_CORE_ERR_AUDIO, packetResult);
        }
        if (packetResult == 0)
        {
          break;
        }
        if (ogg_stream_packetin(&context.stream, &packet) != 0)
        {
          return Fail(detail, MEDIA_CORE_ERR_MUXER, 0);
        }
        while (ogg_stream_pageout(&context.stream, &page))
        {
          if (WriteOggPage(output, page) != 0)
          {
            return Fail(detail, MEDIA_CORE_ERR_IO, errno);
          }
        }
      }
    }
    return MEDIA_CORE_OK;
  }

  int32_t RunOgg(const char *inputPath, const char *outputPath,
                 uint32_t quality, int32_t *detail)
  {
    if (detail)
    {
      *detail = 0;
    }

    if (LowercaseExtension(outputPath) != "ogg")
    {
      return Fail(detail, MEDIA_CORE_ERR_UNSUPPORTED_CONTAINER, 0);
    }

    FILE *inputFile = OpenUtf8(inputPath, "rb");
    if (!inputFile)
    {
      return Fail(detail, MEDIA_CORE_ERR_IO, errno);
    }

    OggVorbisContext context;
    ov_callbacks callbacks{};
    callbacks.read_func = OggReadCallback;
    callbacks.seek_func = OggSeekCallback;
    callbacks.close_func = OggCloseCallback;
    callbacks.tell_func = OggTellCallback;

    const int openResult =
        ov_open_callbacks(inputFile, &context.file, nullptr, 0, callbacks);
    if (openResult != 0)
    {
      fclose(inputFile);
      return Fail(detail, MEDIA_CORE_ERR_DEMUX, openResult);
    }
    context.fileOpen = true;

    vorbis_info *sourceInfo = ov_info(&context.file, -1);
    if (!sourceInfo || sourceInfo->channels <= 0 || sourceInfo->rate <= 0)
    {
      return Fail(detail, MEDIA_CORE_ERR_DEMUX, 0);
    }
    if (sourceInfo->channels > 2)
    {
      return Fail(detail, MEDIA_CORE_ERR_UNSUPPORTED_CODEC, 0);
    }

    const int channels = sourceInfo->channels;
    const long sampleRate = sourceInfo->rate;

    vorbis_info_init(&context.info);
    context.infoInit = true;
    const float encoderQuality =
        static_cast<float>(std::clamp(quality, 1u, 100u) / 100.0);
    if (vorbis_encode_init_vbr(&context.info, channels, sampleRate,
                               encoderQuality) != 0)
    {
      return Fail(detail, MEDIA_CORE_ERR_AUDIO, 0);
    }

    vorbis_comment_init(&context.comment);
    context.commentInit = true;
    vorbis_comment_add_tag(&context.comment, const_cast<char *>("ENCODER"),
                           const_cast<char *>("media_asset_optimizer"));

    if (vorbis_analysis_init(&context.dsp, &context.info) != 0)
    {
      return Fail(detail, MEDIA_CORE_ERR_AUDIO, 0);
    }
    context.dspInit = true;
    if (vorbis_block_init(&context.dsp, &context.block) != 0)
    {
      return Fail(detail, MEDIA_CORE_ERR_AUDIO, 0);
    }
    context.blockInit = true;

    if (ogg_stream_init(&context.stream, 0x4d414f53) != 0)
    {
      return Fail(detail, MEDIA_CORE_ERR_MUXER, 0);
    }
    context.streamInit = true;

    struct OutputRemovalGuard
    {
      const char *path;
      bool keep = false;
      ~OutputRemovalGuard()
      {
        if (!keep && path)
        {
          RemoveUtf8(path);
        }
      }
    } removalGuard{outputPath};

    FILE *outputFile = OpenUtf8(outputPath, "wb");
    if (!outputFile)
    {
      return Fail(detail, MEDIA_CORE_ERR_IO, errno);
    }
    std::unique_ptr<FILE, int (*)(FILE *)> outputGuard(outputFile, &fclose);

    ogg_packet header;
    ogg_packet headerComment;
    ogg_packet headerCode;
    if (vorbis_analysis_headerout(&context.dsp, &context.comment, &header,
                                  &headerComment, &headerCode) != 0)
    {
      return Fail(detail, MEDIA_CORE_ERR_AUDIO, 0);
    }

    for (ogg_packet *packet : {&header, &headerComment, &headerCode})
    {
      if (ogg_stream_packetin(&context.stream, packet) != 0)
      {
        return Fail(detail, MEDIA_CORE_ERR_MUXER, 0);
      }
    }

    ogg_page page;
    while (ogg_stream_flush(&context.stream, &page))
    {
      if (WriteOggPage(outputFile, page) != 0)
      {
        return Fail(detail, MEDIA_CORE_ERR_IO, errno);
      }
    }

    std::vector<int16_t> pcm(
        static_cast<size_t>(kOggReadFrames) * static_cast<size_t>(channels));
    int bitstream = 0;

    for (;;)
    {
      const long bytes = ov_read(
          &context.file, reinterpret_cast<char *>(pcm.data()),
          static_cast<int>(pcm.size() * sizeof(int16_t)), 0, 2, 1,
          &bitstream);
      if (bytes == OV_HOLE)
      {
        continue;
      }
      if (bytes < 0)
      {
        return Fail(detail, MEDIA_CORE_ERR_AUDIO,
                    static_cast<int32_t>(bytes));
      }
      if (bytes == 0)
      {
        break;
      }

      const int frames = static_cast<int>(
          bytes / static_cast<long>(sizeof(int16_t) * channels));
      if (frames <= 0)
      {
        continue;
      }

      float **analysis = vorbis_analysis_buffer(&context.dsp, frames);
      if (!analysis)
      {
        return Fail(detail, MEDIA_CORE_ERR_AUDIO, 0);
      }
      for (int frame = 0; frame < frames; ++frame)
      {
        for (int channel = 0; channel < channels; ++channel)
        {
          const size_t index =
              static_cast<size_t>(frame) * static_cast<size_t>(channels) +
              static_cast<size_t>(channel);
          analysis[channel][frame] =
              static_cast<float>(pcm[index]) / 32768.0f;
        }
      }
      if (vorbis_analysis_wrote(&context.dsp, frames) != 0)
      {
        return Fail(detail, MEDIA_CORE_ERR_AUDIO, 0);
      }

      const int32_t drainStatus =
          DrainOggEncoder(context, outputFile, detail);
      if (drainStatus != MEDIA_CORE_OK)
      {
        return drainStatus;
      }
    }

    if (vorbis_analysis_wrote(&context.dsp, 0) != 0)
    {
      return Fail(detail, MEDIA_CORE_ERR_AUDIO, 0);
    }
    const int32_t drainStatus = DrainOggEncoder(context, outputFile, detail);
    if (drainStatus != MEDIA_CORE_OK)
    {
      return drainStatus;
    }

    while (ogg_stream_flush(&context.stream, &page))
    {
      if (WriteOggPage(outputFile, page) != 0)
      {
        return Fail(detail, MEDIA_CORE_ERR_IO, errno);
      }
    }

    if (fflush(outputFile) != 0)
    {
      return Fail(detail, MEDIA_CORE_ERR_IO, errno);
    }

    removalGuard.keep = true;
    return MEDIA_CORE_OK;
  }

} // namespace

extern "C" int32_t media_core_transcode_ogg(
    const char *input_path_utf8,
    const char *output_path_utf8,
    uint32_t quality,
    int32_t *out_code)
{
  if (out_code)
  {
    *out_code = 0;
  }
  if (!input_path_utf8 || !output_path_utf8)
  {
    return Fail(out_code, MEDIA_CORE_ERR_INVALID_ARG, 0);
  }

  if (quality == 0)
  {
    quality = 85;
  }
  if (quality > 100)
  {
    quality = 100;
  }
  if (quality < 1)
  {
    quality = 1;
  }

  return RunOgg(input_path_utf8, output_path_utf8, quality, out_code);
}

extern "C" int32_t media_core_transcode_webm(
    const char *input_path_utf8,
    const char *output_path_utf8,
    uint32_t quality,
    int32_t *out_code)
{
  if (out_code)
  {
    *out_code = 0;
  }
  if (!input_path_utf8 || !output_path_utf8)
  {
    return Fail(out_code, MEDIA_CORE_ERR_INVALID_ARG, 0);
  }

  if (quality == 0)
  {
    quality = 85;
  }
  if (quality > 100)
  {
    quality = 100;
  }

  return Run(input_path_utf8, output_path_utf8, quality, out_code);
}
