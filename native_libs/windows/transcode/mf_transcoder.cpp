#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <mfapi.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <codecapi.h>
#include <mferror.h>
#include <wrl/client.h>

#include "mf_transcoder.h"

#include <algorithm>
#include <cmath>
#include <cwctype>
#include <string>

using Microsoft::WRL::ComPtr;

namespace
{

  class OutputFileGuard
  {
  public:
    OutputFileGuard(const std::wstring &path, bool &created)
        : path_(path), created_(created) {}

    ~OutputFileGuard()
    {
      if (created_ && !completed_)
      {
        DeleteFileW(path_.c_str());
      }
    }

    void Complete() { completed_ = true; }

  private:
    const std::wstring &path_;
    bool &created_;
    bool completed_ = false;
  };

  bool Utf8ToWide(const char *utf8, std::wstring &out)
  {
    if (!utf8)
      return false;
    int len = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8, -1, nullptr, 0);
    if (len <= 0)
      return false;
    out.resize(static_cast<size_t>(len));
    int written = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8, -1, out.data(), len);
    if (written <= 0)
      return false;
    if (!out.empty() && out.back() == L'\0')
    {
      out.pop_back();
    }
    return true;
  }

  std::wstring GetLowercaseExtension(const std::wstring &path)
  {
    const size_t separator = path.find_last_of(L"/\\");
    const size_t dot = path.find_last_of(L'.');
    if (dot == std::wstring::npos ||
        (separator != std::wstring::npos && dot < separator))
    {
      return L"";
    }

    std::wstring extension = path.substr(dot + 1);
    std::transform(extension.begin(), extension.end(), extension.begin(),
                   [](wchar_t c)
                   { return static_cast<wchar_t>(std::towlower(c)); });
    return extension;
  }

  bool IsSupportedSinkContainer(const std::wstring &extension,
                                bool hasVideo,
                                bool hasAudio)
  {
    const bool mp4Family = extension == L"mp4" || extension == L"m4v" ||
                           extension == L"mov" || extension == L"3gp" ||
                           extension == L"3g2";
    if (mp4Family)
    {
      return hasVideo || hasAudio;
    }

    const bool audioOnly = hasAudio && !hasVideo;
    return audioOnly && (extension == L"mp3" || extension == L"m4a" ||
                         extension == L"aac" || extension == L"wav");
  }

  UINT32 SelectAacSampleRate(UINT32 sourceRate)
  {
    return sourceRate == 48000u ? 48000u : 44100u;
  }

  UINT32 SelectAacAvgBytesPerSec(UINT32 quality)
  {
    // MF AAC encoder supports 96, 128, 160, and 192 kbps.
    if (quality < 72u)
      return 12000u;
    if (quality < 90u)
      return 16000u;
    if (quality < 97u)
      return 20000u;
    return 24000u;
  }

  UINT32 SelectWavSampleRate(UINT32 sourceRate, UINT32 quality)
  {
    // WAV is uncompressed PCM, so the only way to reduce size is to lower the
    // sample rate (channels and 16-bit depth are preserved). Quality 90+ keeps
    // the source rate; lower values trade fidelity for smaller files.
    UINT32 cap = 8000u;
    if (quality >= 90u)
      cap = 48000u;
    else if (quality >= 85u)
      cap = 32000u;
    else if (quality >= 70u)
      cap = 22050u;
    else if (quality >= 50u)
      cap = 16000u;
    else if (quality >= 30u)
      cap = 11025u;

    if (sourceRate == 0)
      return 44100u;
    return sourceRate < cap ? sourceRate : cap;
  }

  void FindSourceStreamIndex(IMFSourceReader *reader,
                             const GUID &targetMajorType,
                             bool &outFound,
                             DWORD &outStreamIndex)
  {
    outFound = false;
    outStreamIndex = MF_SOURCE_READER_INVALID_STREAM_INDEX;
    if (!reader)
      return;

    for (DWORD i = 0;; ++i)
    {
      ComPtr<IMFMediaType> nativeType;
      HRESULT hr = reader->GetNativeMediaType(i, 0, &nativeType);
      if (FAILED(hr) || !nativeType)
      {
        break;
      }

      BOOL selected = FALSE;
      if (FAILED(reader->GetStreamSelection(i, &selected)) || !selected)
      {
        continue;
      }

      GUID majorType = GUID_NULL;
      if (SUCCEEDED(nativeType->GetGUID(MF_MT_MAJOR_TYPE, &majorType)) &&
          majorType == targetMajorType)
      {
        outFound = true;
        outStreamIndex = i;
        return;
      }
    }
  }

  void SetVariantUint32(IMFAttributes *attrs,
                        const GUID &key,
                        UINT32 value,
                        bool required,
                        HRESULT &lastHr)
  {
    if (!attrs)
      return;
    PROPVARIANT v;
    PropVariantInit(&v);
    v.vt = VT_UI4;
    v.ulVal = value;
    HRESULT hr = attrs->SetItem(key, v);
    PropVariantClear(&v);
    if (FAILED(hr))
    {
      lastHr = hr;
      if (required)
      {
        throw hr;
      }
    }
  }

  void ConfigureH264QualityAttrs(IMFAttributes *attrs, UINT32 quality, HRESULT &lastHr)
  {
    // Only the properties required by the H.264 encoder are passed through the
    // sink writer's encoding parameters. Some encoders reject the optional
    // tuning properties (CABAC, B-frames, low-latency, quality-vs-speed) with
    // MF_E_INVALIDTYPE during SetInputMediaType.
    SetVariantUint32(attrs, CODECAPI_AVEncCommonRateControlMode,
                     eAVEncCommonRateControlMode_Quality, true, lastHr);
    SetVariantUint32(attrs, CODECAPI_AVEncCommonQuality, quality, true, lastHr);
  }

  UINT32 ComputeTargetVideoBitrate(UINT32 width,
                                   UINT32 height,
                                   UINT32 fpsNum,
                                   UINT32 fpsDen,
                                   UINT32 quality)
  {
    if (width == 0 || height == 0)
      return 1000000u;
    if (fpsDen == 0)
      fpsDen = 1;

    double fps = static_cast<double>(fpsNum) / static_cast<double>(fpsDen);
    if (!(fps > 0.0))
      fps = 30.0;
    // Very high frame rates do not need a proportionally larger bitrate.
    if (fps > 60.0)
      fps = 60.0;

    // The H.264 encoder requires MF_MT_AVG_BITRATE to be non-zero even when
    // quality-based rate control is used. Keep it in a sensible range so the
    // value is also usable as a fallback for encoders that ignore the quality
    // attribute.
    double bpp = 0.02 + 0.0008 * static_cast<double>(quality);
    double bitsPerSecond =
        static_cast<double>(width) * static_cast<double>(height) * fps * bpp;
    bitsPerSecond = std::clamp(bitsPerSecond, 250000.0, 50000000.0);
    return static_cast<UINT32>(bitsPerSecond);
  }

  int32_t RunTranscode(const std::wstring &inputPath,
                       const std::wstring &outputPath,
                       UINT32 quality,
                       bool &outputCreated,
                       HRESULT &lastHr)
  {
    // Declared before the COM pointers so it is destroyed after they release the file.
    OutputFileGuard outputGuard(outputPath, outputCreated);
    ComPtr<IMFSourceReader> reader;
    ComPtr<IMFSinkWriter> writer;

    lastHr = MFCreateSourceReaderFromURL(inputPath.c_str(), nullptr, &reader);
    if (FAILED(lastHr))
      return MF_TRANSCODE_ERR_SOURCE_READER;

    bool hasVideo = false;
    DWORD srcVideoStream = MF_SOURCE_READER_INVALID_STREAM_INDEX;
    FindSourceStreamIndex(reader.Get(), MFMediaType_Video, hasVideo, srcVideoStream);

    bool hasAudio = false;
    DWORD srcAudioStream = MF_SOURCE_READER_INVALID_STREAM_INDEX;
    FindSourceStreamIndex(reader.Get(), MFMediaType_Audio, hasAudio, srcAudioStream);

    if (!hasVideo && !hasAudio)
    {
      lastHr = MF_E_INVALIDMEDIATYPE;
      return MF_TRANSCODE_ERR_STREAM_SETUP;
    }

    const std::wstring extension = GetLowercaseExtension(outputPath);
    if (!IsSupportedSinkContainer(extension, hasVideo, hasAudio))
    {
      lastHr = E_INVALIDARG;
      return MF_TRANSCODE_ERR_UNSUPPORTED_CONTAINER;
    }

    // Audio-only outputs need an explicit container; the sink writer's
    // extension mapping does not cover raw ADTS AAC. Video outputs use the
    // sink writer's extension mapping, which supports the MP4 family.
    ComPtr<IMFAttributes> sinkAttrs;
    if (!hasVideo && hasAudio &&
        (extension == L"aac" || extension == L"wav" || extension == L"m4a"))
    {
      lastHr = MFCreateAttributes(&sinkAttrs, 1);
      if (FAILED(lastHr))
        return MF_TRANSCODE_ERR_SINK_WRITER;

      GUID containerType = MFTranscodeContainerType_MPEG4;
      if (extension == L"aac")
        containerType = MFTranscodeContainerType_ADTS;
      else if (extension == L"wav")
        containerType = MFTranscodeContainerType_WAVE;

      lastHr = sinkAttrs->SetGUID(MF_TRANSCODE_CONTAINERTYPE, containerType);
      if (FAILED(lastHr))
        return MF_TRANSCODE_ERR_SINK_WRITER;
    }

    lastHr = MFCreateSinkWriterFromURL(outputPath.c_str(), nullptr, sinkAttrs.Get(), &writer);
    if (FAILED(lastHr))
      return MF_TRANSCODE_ERR_SINK_WRITER;

    outputCreated = true;

    DWORD sinkVideoStream = static_cast<DWORD>(-1);
    DWORD sinkAudioStream = static_cast<DWORD>(-1);

    // --- 1. Video Stream (only when input contains a video stream) ---
    if (hasVideo)
    {
      ComPtr<IMFMediaType> nativeVideoType;
      lastHr = reader->GetNativeMediaType(srcVideoStream, 0, &nativeVideoType);
      if (FAILED(lastHr))
        return MF_TRANSCODE_ERR_MEDIA_TYPE;

      UINT32 width = 0, height = 0;
      UINT32 fpsNum = 30, fpsDen = 1;
      MFGetAttributeSize(nativeVideoType.Get(), MF_MT_FRAME_SIZE, &width, &height);
      if (FAILED(MFGetAttributeRatio(nativeVideoType.Get(), MF_MT_FRAME_RATE, &fpsNum, &fpsDen)) ||
          fpsNum == 0 || fpsDen == 0)
      {
        fpsNum = 30;
        fpsDen = 1;
      }

      UINT32 parNum = 1, parDen = 1;
      if (FAILED(MFGetAttributeRatio(nativeVideoType.Get(), MF_MT_PIXEL_ASPECT_RATIO,
                                     &parNum, &parDen)) ||
          parNum == 0 || parDen == 0)
      {
        parNum = 1;
        parDen = 1;
      }

      const UINT32 videoBitrate =
          ComputeTargetVideoBitrate(width, height, fpsNum, fpsDen, quality);

      ComPtr<IMFMediaType> readerVideoOut;
      lastHr = MFCreateMediaType(&readerVideoOut);
      if (FAILED(lastHr))
        return MF_TRANSCODE_ERR_MEDIA_TYPE;

      readerVideoOut->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Video);
      readerVideoOut->SetGUID(MF_MT_SUBTYPE, MFVideoFormat_NV12);
      MFSetAttributeSize(readerVideoOut.Get(), MF_MT_FRAME_SIZE, width, height);
      MFSetAttributeRatio(readerVideoOut.Get(), MF_MT_FRAME_RATE, fpsNum, fpsDen);

      lastHr = reader->SetCurrentMediaType(srcVideoStream, nullptr, readerVideoOut.Get());
      if (FAILED(lastHr))
        return MF_TRANSCODE_ERR_MEDIA_TYPE;

      ComPtr<IMFMediaType> sinkVideoOut;
      lastHr = MFCreateMediaType(&sinkVideoOut);
      if (FAILED(lastHr))
        return MF_TRANSCODE_ERR_MEDIA_TYPE;

      sinkVideoOut->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Video);
      sinkVideoOut->SetGUID(MF_MT_SUBTYPE, MFVideoFormat_H264);
      MFSetAttributeSize(sinkVideoOut.Get(), MF_MT_FRAME_SIZE, width, height);
      MFSetAttributeRatio(sinkVideoOut.Get(), MF_MT_FRAME_RATE, fpsNum, fpsDen);
      sinkVideoOut->SetUINT32(MF_MT_INTERLACE_MODE, MFVideoInterlace_Progressive);
      sinkVideoOut->SetUINT32(MF_MT_AVG_BITRATE, videoBitrate);
      sinkVideoOut->SetUINT32(MF_MT_MPEG2_PROFILE, eAVEncH264VProfile_High);
      MFSetAttributeRatio(sinkVideoOut.Get(), MF_MT_PIXEL_ASPECT_RATIO, parNum, parDen);

      lastHr = writer->AddStream(sinkVideoOut.Get(), &sinkVideoStream);
      if (FAILED(lastHr))
        return MF_TRANSCODE_ERR_STREAM_SETUP;

      ComPtr<IMFMediaType> sinkVideoIn;
      lastHr = MFCreateMediaType(&sinkVideoIn);
      if (FAILED(lastHr))
        return MF_TRANSCODE_ERR_MEDIA_TYPE;

      sinkVideoIn->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Video);
      sinkVideoIn->SetGUID(MF_MT_SUBTYPE, MFVideoFormat_NV12);
      MFSetAttributeSize(sinkVideoIn.Get(), MF_MT_FRAME_SIZE, width, height);
      MFSetAttributeRatio(sinkVideoIn.Get(), MF_MT_FRAME_RATE, fpsNum, fpsDen);
      sinkVideoIn->SetUINT32(MF_MT_INTERLACE_MODE, MFVideoInterlace_Progressive);
      MFSetAttributeRatio(sinkVideoIn.Get(), MF_MT_PIXEL_ASPECT_RATIO, parNum, parDen);

      ComPtr<IMFAttributes> encAttrs;
      lastHr = MFCreateAttributes(&encAttrs, 2);
      if (FAILED(lastHr))
        return MF_TRANSCODE_ERR_STREAM_SETUP;

      try
      {
        ConfigureH264QualityAttrs(encAttrs.Get(), quality, lastHr);
      }
      catch (HRESULT hr)
      {
        lastHr = hr;
        return MF_TRANSCODE_ERR_STREAM_SETUP;
      }

      lastHr = writer->SetInputMediaType(sinkVideoStream, sinkVideoIn.Get(), encAttrs.Get());
      if (FAILED(lastHr))
        return MF_TRANSCODE_ERR_STREAM_SETUP;
    }

    // --- 2. Audio Stream (only when input contains an audio stream) ---
    if (hasAudio)
    {
      ComPtr<IMFMediaType> nativeAudioType;
      lastHr = reader->GetNativeMediaType(srcAudioStream, 0, &nativeAudioType);
      if (FAILED(lastHr))
        return MF_TRANSCODE_ERR_MEDIA_TYPE;

      UINT32 channels = 2;
      UINT32 nativeChannels = 0;
      if (SUCCEEDED(nativeAudioType->GetUINT32(MF_MT_AUDIO_NUM_CHANNELS, &nativeChannels)) &&
          nativeChannels > 0)
      {
        channels = (nativeChannels == 1) ? 1 : 2;
      }

      UINT32 nativeSampleRate = 44100;
      UINT32 sr = 0;
      if (SUCCEEDED(nativeAudioType->GetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, &sr)) &&
          sr > 0)
      {
        nativeSampleRate = sr;
      }

      const bool outputAac = !hasVideo && extension == L"aac";
      const bool outputWav = !hasVideo && extension == L"wav";
      const bool outputMp3 = !outputAac && !outputWav;

      UINT32 sampleRate = 44100;
      if (outputAac)
      {
        sampleRate = SelectAacSampleRate(nativeSampleRate);
      }
      else if (outputWav)
      {
        sampleRate = SelectWavSampleRate(nativeSampleRate, quality);
      }

      const UINT32 bitsPerSample = 16;
      const UINT32 blockAlign = channels * (bitsPerSample / 8);
      const UINT32 pcmAvgBytesPerSec = sampleRate * blockAlign;

      ComPtr<IMFMediaType> readerAudioOut;
      lastHr = MFCreateMediaType(&readerAudioOut);
      if (FAILED(lastHr))
        return MF_TRANSCODE_ERR_MEDIA_TYPE;

      readerAudioOut->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio);
      readerAudioOut->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_PCM);
      readerAudioOut->SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, channels);
      readerAudioOut->SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, sampleRate);
      readerAudioOut->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, bitsPerSample);
      readerAudioOut->SetUINT32(MF_MT_AUDIO_BLOCK_ALIGNMENT, blockAlign);
      readerAudioOut->SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND, pcmAvgBytesPerSec);

      lastHr = reader->SetCurrentMediaType(srcAudioStream, nullptr, readerAudioOut.Get());
      if (FAILED(lastHr))
        return (outputAac || outputWav) ? MF_TRANSCODE_ERR_AUDIO_DECODE
                                        : MF_TRANSCODE_ERR_MEDIA_TYPE;

      ComPtr<IMFMediaType> sinkAudioOut;
      lastHr = MFCreateMediaType(&sinkAudioOut);
      if (FAILED(lastHr))
        return MF_TRANSCODE_ERR_MEDIA_TYPE;

      sinkAudioOut->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio);
      sinkAudioOut->SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, channels);
      sinkAudioOut->SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, sampleRate);
      if (outputAac)
      {
        sinkAudioOut->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_AAC);
        sinkAudioOut->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, 16);
        sinkAudioOut->SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND,
                                SelectAacAvgBytesPerSec(quality));
        sinkAudioOut->SetUINT32(MF_MT_AUDIO_BLOCK_ALIGNMENT, 1);
        sinkAudioOut->SetUINT32(MF_MT_FIXED_SIZE_SAMPLES, TRUE);
        sinkAudioOut->SetUINT32(MF_MT_AAC_AUDIO_PROFILE_LEVEL_INDICATION, 0x29);
        // Raw AAC; the ADTS media sink adds the ADTS headers.
        sinkAudioOut->SetUINT32(MF_MT_AAC_PAYLOAD_TYPE, 0);
      }
      else if (outputWav)
      {
        sinkAudioOut->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_PCM);
        sinkAudioOut->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, bitsPerSample);
        sinkAudioOut->SetUINT32(MF_MT_AUDIO_BLOCK_ALIGNMENT, blockAlign);
        sinkAudioOut->SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND, pcmAvgBytesPerSec);
      }
      else
      {
        // Media Foundation's MP3 encoder supports 128 kbps at 44100 Hz.
        const UINT32 mp3AvgBytesPerSec = 128000 / 8;
        sinkAudioOut->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_MP3);
        sinkAudioOut->SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND, mp3AvgBytesPerSec);
      }

      lastHr = writer->AddStream(sinkAudioOut.Get(), &sinkAudioStream);
      if (FAILED(lastHr))
        return outputMp3 ? MF_TRANSCODE_ERR_STREAM_SETUP : MF_TRANSCODE_ERR_AUDIO_ENCODE;

      ComPtr<IMFMediaType> sinkAudioIn;
      lastHr = MFCreateMediaType(&sinkAudioIn);
      if (FAILED(lastHr))
        return MF_TRANSCODE_ERR_MEDIA_TYPE;

      sinkAudioIn->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio);
      sinkAudioIn->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_PCM);
      sinkAudioIn->SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, channels);
      sinkAudioIn->SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, sampleRate);
      sinkAudioIn->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, bitsPerSample);
      sinkAudioIn->SetUINT32(MF_MT_AUDIO_BLOCK_ALIGNMENT, blockAlign);
      sinkAudioIn->SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND, pcmAvgBytesPerSec);

      lastHr = writer->SetInputMediaType(sinkAudioStream, sinkAudioIn.Get(), nullptr);
      if (FAILED(lastHr))
        return outputMp3 ? MF_TRANSCODE_ERR_STREAM_SETUP : MF_TRANSCODE_ERR_AUDIO_ENCODE;
    }

    lastHr = writer->BeginWriting();
    if (FAILED(lastHr))
      return MF_TRANSCODE_ERR_PIPELINE;

    // --- 3. Sample Loop ---
    while (true)
    {
      DWORD streamIndex = 0;
      DWORD flags = 0;
      LONGLONG timestamp = 0;
      ComPtr<IMFSample> sample;

      lastHr = reader->ReadSample(
          static_cast<DWORD>(MF_SOURCE_READER_ANY_STREAM),
          0,
          &streamIndex,
          &flags,
          &timestamp,
          &sample);
      if (FAILED(lastHr))
        return MF_TRANSCODE_ERR_PIPELINE;

      if (flags & MF_SOURCE_READERF_ENDOFSTREAM)
      {
        break;
      }

      if (flags & MF_SOURCE_READERF_STREAMTICK)
      {
        if (hasVideo && streamIndex == srcVideoStream)
        {
          writer->SendStreamTick(sinkVideoStream, timestamp);
        }
        else if (hasAudio && streamIndex == srcAudioStream)
        {
          writer->SendStreamTick(sinkAudioStream, timestamp);
        }
        continue;
      }

      if (sample)
      {
        if (hasVideo && streamIndex == srcVideoStream)
        {
          lastHr = writer->WriteSample(sinkVideoStream, sample.Get());
          if (FAILED(lastHr))
            return MF_TRANSCODE_ERR_PIPELINE;
        }
        else if (hasAudio && streamIndex == srcAudioStream)
        {
          lastHr = writer->WriteSample(sinkAudioStream, sample.Get());
          if (FAILED(lastHr))
            return MF_TRANSCODE_ERR_PIPELINE;
        }
      }
    }

    if (hasVideo)
    {
      writer->NotifyEndOfSegment(sinkVideoStream);
    }
    if (hasAudio)
    {
      writer->NotifyEndOfSegment(sinkAudioStream);
    }

    lastHr = writer->Finalize();
    if (FAILED(lastHr))
      return MF_TRANSCODE_ERR_PIPELINE;

    outputGuard.Complete();
    return MF_TRANSCODE_OK;
  }

} // namespace

extern "C" int32_t mf_transcode_to_h264_mp3(
    const char *input_path_utf8,
    const char *output_path_utf8,
    uint32_t quality,
    int32_t *out_hresult)
{
  HRESULT lastHr = S_OK;
  auto setHr = [&](HRESULT hr)
  {
    lastHr = hr;
    if (out_hresult)
    {
      *out_hresult = static_cast<int32_t>(hr);
    }
  };

  if (!input_path_utf8 || !output_path_utf8)
  {
    setHr(E_POINTER);
    return MF_TRANSCODE_ERR_INVALID_ARG;
  }

  std::wstring wideInput;
  std::wstring wideOutput;
  if (!Utf8ToWide(input_path_utf8, wideInput) || !Utf8ToWide(output_path_utf8, wideOutput))
  {
    setHr(E_INVALIDARG);
    return MF_TRANSCODE_ERR_UTF8_CONVERT;
  }

  UINT32 qualityLevel = (quality == 0) ? 85u : quality;
  if (qualityLevel > 100u)
    qualityLevel = 100u;

  HRESULT hrCo = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
  bool didInitCom = SUCCEEDED(hrCo);
  if (FAILED(hrCo) && hrCo != RPC_E_CHANGED_MODE)
  {
    setHr(hrCo);
    return MF_TRANSCODE_ERR_COM_INIT;
  }

  HRESULT hrMf = MFStartup(MF_VERSION, MFSTARTUP_NOSOCKET);
  if (FAILED(hrMf))
  {
    if (didInitCom)
      CoUninitialize();
    setHr(hrMf);
    return MF_TRANSCODE_ERR_MF_STARTUP;
  }

  bool outputCreated = false;
  int32_t status = RunTranscode(wideInput, wideOutput, qualityLevel, outputCreated, lastHr);
  setHr(lastHr);

  MFShutdown();
  if (didInitCom)
  {
    CoUninitialize();
  }

  return status;
}