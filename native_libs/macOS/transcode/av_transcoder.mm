#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <AudioToolbox/AudioToolbox.h>
#import <Foundation/Foundation.h>

#include "av_transcoder.h"
#include "lame.h"
#include <dispatch/dispatch.h>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <memory>
#include <string>
#include <vector>

namespace {

const int32_t kAvTranscodeUnsupportedAudioOnly = -14;
const int32_t kParamErr = -50;

class OutputFileGuard {
 public:
  explicit OutputFileGuard(const std::string& path) : path_(path) {}
  ~OutputFileGuard() {
    if (!completed_) {
      if (writer_) {
        [writer_ cancelWriting];
      }
      std::remove(path_.c_str());
    }
  }
  void SetWriter(AVAssetWriter* writer) { writer_ = writer; }
  void Complete() { completed_ = true; }

 private:
  std::string path_;
  __unsafe_unretained AVAssetWriter* writer_ = nil;
  bool completed_ = false;
};

NSInteger ComputeTargetVideoBitrate(CGSize size, double fps, uint32_t quality) {
  if (quality == 0) quality = 85;
  if (quality > 100) quality = 100;
  if (fps <= 1.0) fps = 30.0;

  double pixels = std::max(1.0, static_cast<double>(size.width) * static_cast<double>(size.height));
  double qNorm = static_cast<double>(quality) / 85.0;
  double fpsScale = fps / 30.0;
  double bitsPerSecond = pixels * fpsScale * 0.12 * std::pow(qNorm, 1.4);

  double clamped = std::clamp(bitsPerSecond, 250000.0, 50000000.0);
  return static_cast<NSInteger>(std::llround(clamped));
}

NSString* LowercaseExtension(NSString* path) {
  return [[path pathExtension] lowercaseString];
}

BOOL IsSupportedOutputContainer(NSString* outputPath) {
  NSString* ext = LowercaseExtension(outputPath);
  return [ext isEqualToString:@"mp4"] || [ext isEqualToString:@"m4v"] ||
         [ext isEqualToString:@"mov"];
}

AVFileType SelectOutputFileType(NSString* outputPath) {
  if ([LowercaseExtension(outputPath) isEqualToString:@"mov"]) {
    return AVFileTypeQuickTimeMovie;
  }
  return AVFileTypeMPEG4;
}

int32_t RunTranscode(NSString* inputPath,
                     NSString* outputPath,
                     uint32_t quality,
                     int32_t& outCode) {
  outCode = noErr;

  NSURL* inputUrl = [NSURL fileURLWithPath:inputPath];
  NSURL* outputUrl = [NSURL fileURLWithPath:outputPath];
  NSFileManager* fm = [NSFileManager defaultManager];

  NSDictionary* assetOpts = @{ AVURLAssetPreferPreciseDurationAndTimingKey : @YES };
  AVURLAsset* asset = [AVURLAsset URLAssetWithURL:inputUrl options:assetOpts];

  NSArray<AVAssetTrack*>* videoTracks = [asset tracksWithMediaType:AVMediaTypeVideo];
  NSArray<AVAssetTrack*>* audioTracks = [asset tracksWithMediaType:AVMediaTypeAudio];

  BOOL hasVideo = (videoTracks.count > 0);
  BOOL hasAudio = (audioTracks.count > 0);

  if (!hasVideo && !hasAudio) {
    outCode = -7;
    return AV_TRANSCODER_ERR_STREAM_SETUP;
  }

  if (!hasVideo && hasAudio) {
    outCode = kAvTranscodeUnsupportedAudioOnly;
    return AV_TRANSCODER_ERR_UNSUPPORTED_AUDIO_ONLY;
  }

  if (!IsSupportedOutputContainer(outputPath)) {
    outCode = kParamErr;
    return AV_TRANSCODER_ERR_UNSUPPORTED_CONTAINER;
  }

  NSError* error = nil;
  AVAssetReader* reader = [[AVAssetReader alloc] initWithAsset:asset error:&error];
  if (!reader || error) {
    outCode = error ? static_cast<int32_t>(error.code) : -1;
    return AV_TRANSCODER_ERR_READER_INIT;
  }

  if ([fm fileExistsAtPath:outputPath]) {
    NSError* removeErr = nil;
    [fm removeItemAtPath:outputPath error:&removeErr];
  }
  OutputFileGuard outputGuard([outputPath UTF8String] ? [outputPath UTF8String] : "");

  AVFileType fileType = SelectOutputFileType(outputPath);
  AVAssetWriter* writer = [[AVAssetWriter alloc] initWithURL:outputUrl fileType:fileType error:&error];
  if (!writer || error) {
    outCode = error ? static_cast<int32_t>(error.code) : -2;
    return AV_TRANSCODER_ERR_WRITER_INIT;
  }
  outputGuard.SetWriter(writer);

  AVAssetReaderTrackOutput* videoReaderOut = nil;
  AVAssetWriterInput* videoWriterIn = nil;

  // --- 1. Video Track (only when input has video) ---
  if (hasVideo) {
    AVAssetTrack* srcVideoTrack = videoTracks.firstObject;
    CGSize natSize = srcVideoTrack.naturalSize;
    CGAffineTransform prefTransform = srcVideoTrack.preferredTransform;
    // Keep the buffer dimensions in the track's natural orientation and let
    // writerInput.transform carry the rotation. Using transformed dimensions
    // here would rotate the pixels twice.
    uint32_t width = static_cast<uint32_t>(std::max(1.0, std::abs(natSize.width)));
    uint32_t height = static_cast<uint32_t>(std::max(1.0, std::abs(natSize.height)));

    float nominalFps = srcVideoTrack.nominalFrameRate;
    double fps = nominalFps > 1.0f ? static_cast<double>(nominalFps) : 30.0;

    NSDictionary* readerVideoSettings = @{
      (id)kCVPixelBufferPixelFormatTypeKey : @(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)
    };
    videoReaderOut = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:srcVideoTrack
                                                               outputSettings:readerVideoSettings];
    videoReaderOut.alwaysCopiesSampleData = NO;
    if (![reader canAddOutput:videoReaderOut]) {
      outCode = -3;
      return AV_TRANSCODER_ERR_STREAM_SETUP;
    }
    [reader addOutput:videoReaderOut];

    NSInteger targetBitrate = ComputeTargetVideoBitrate(CGSizeMake(width, height), fps, quality);
    NSDictionary* compressionProps = @{
      AVVideoAverageBitRateKey : @(targetBitrate),
      AVVideoProfileLevelKey : AVVideoProfileLevelH264HighAutoLevel,
      AVVideoAllowFrameReorderingKey : @YES
    };

    NSDictionary* writerVideoSettings = @{
      AVVideoCodecKey : AVVideoCodecTypeH264,
      AVVideoWidthKey : @(width),
      AVVideoHeightKey : @(height),
      AVVideoCompressionPropertiesKey : compressionProps
    };

    videoWriterIn = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo
                                                     outputSettings:writerVideoSettings];
    videoWriterIn.expectsMediaDataInRealTime = NO;
    videoWriterIn.transform = prefTransform;

    if (![writer canAddInput:videoWriterIn]) {
      outCode = -4;
      return AV_TRANSCODER_ERR_STREAM_SETUP;
    }
    [writer addInput:videoWriterIn];
  }

  AVAssetReaderTrackOutput* audioReaderOut = nil;
  AVAssetWriterInput* audioWriterIn = nil;

  // --- 2. Audio Track (only when input has audio) ---
  if (hasAudio) {
    AVAssetTrack* srcAudioTrack = audioTracks.firstObject;

    uint32_t channels = 2;
    CMFormatDescriptionRef fmtDesc = (__bridge CMFormatDescriptionRef)srcAudioTrack.formatDescriptions.firstObject;
    if (fmtDesc) {
      const AudioStreamBasicDescription* asbd = CMAudioFormatDescriptionGetStreamBasicDescription(fmtDesc);
      if (asbd && asbd->mChannelsPerFrame > 0) {
        channels = (asbd->mChannelsPerFrame == 1) ? 1 : 2;
      }
    }

    const double sampleRate = 44100.0;
    const uint32_t bitsPerChannel = 16;
    const NSInteger aacBitrateBps = 128000;

    NSDictionary* readerAudioSettings = @{
      AVFormatIDKey : @(kAudioFormatLinearPCM),
      AVSampleRateKey : @(sampleRate),
      AVNumberOfChannelsKey : @(channels),
      AVLinearPCMBitDepthKey : @(bitsPerChannel),
      AVLinearPCMIsFloatKey : @NO,
      AVLinearPCMIsBigEndianKey : @NO,
      AVLinearPCMIsNonInterleaved : @NO
    };

    audioReaderOut = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:srcAudioTrack
                                                               outputSettings:readerAudioSettings];
    audioReaderOut.alwaysCopiesSampleData = NO;
    if (![reader canAddOutput:audioReaderOut]) {
      outCode = -5;
      return AV_TRANSCODER_ERR_STREAM_SETUP;
    }
    [reader addOutput:audioReaderOut];

    NSDictionary* writerAudioSettings = @{
      AVFormatIDKey : @(kAudioFormatMPEG4AAC),
      AVSampleRateKey : @(sampleRate),
      AVNumberOfChannelsKey : @(channels),
      AVEncoderBitRateKey : @(aacBitrateBps)
    };

    audioWriterIn = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeAudio
                                                     outputSettings:writerAudioSettings];
    audioWriterIn.expectsMediaDataInRealTime = NO;

    if (![writer canAddInput:audioWriterIn]) {
      outCode = -6;
      return AV_TRANSCODER_ERR_STREAM_SETUP;
    }
    [writer addInput:audioWriterIn];
  }

  if (![reader startReading]) {
    outCode = reader.error ? static_cast<int32_t>(reader.error.code) : -8;
    return AV_TRANSCODER_ERR_PIPELINE;
  }

  if (![writer startWriting]) {
    outCode = writer.error ? static_cast<int32_t>(writer.error.code) : -9;
    [reader cancelReading];
    return AV_TRANSCODER_ERR_PIPELINE;
  }

  [writer startSessionAtSourceTime:kCMTimeZero];

  dispatch_group_t group = dispatch_group_create();
  __block BOOL pumpFailed = NO;
  __block int32_t pumpErrCode = noErr;

  if (hasVideo && videoWriterIn && videoReaderOut) {
    dispatch_group_enter(group);
    dispatch_queue_t vQueue = dispatch_queue_create("av.transcoder.video", DISPATCH_QUEUE_SERIAL);
    [videoWriterIn requestMediaDataWhenReadyOnQueue:vQueue usingBlock:^{
      while ([videoWriterIn isReadyForMoreMediaData]) {
        if (pumpFailed || [reader status] != AVAssetReaderStatusReading) {
          [videoWriterIn markAsFinished];
          dispatch_group_leave(group);
          return;
        }
        CMSampleBufferRef sample = [videoReaderOut copyNextSampleBuffer];
        if (sample) {
          BOOL ok = [videoWriterIn appendSampleBuffer:sample];
          CFRelease(sample);
          if (!ok) {
            pumpFailed = YES;
            pumpErrCode = writer.error ? static_cast<int32_t>(writer.error.code) : -10;
            [videoWriterIn markAsFinished];
            dispatch_group_leave(group);
            return;
          }
        } else {
          [videoWriterIn markAsFinished];
          dispatch_group_leave(group);
          return;
        }
      }
    }];
  }

  if (hasAudio && audioWriterIn && audioReaderOut) {
    dispatch_group_enter(group);
    dispatch_queue_t aQueue = dispatch_queue_create("av.transcoder.audio", DISPATCH_QUEUE_SERIAL);
    [audioWriterIn requestMediaDataWhenReadyOnQueue:aQueue usingBlock:^{
      while ([audioWriterIn isReadyForMoreMediaData]) {
        if (pumpFailed || [reader status] != AVAssetReaderStatusReading) {
          [audioWriterIn markAsFinished];
          dispatch_group_leave(group);
          return;
        }
        CMSampleBufferRef sample = [audioReaderOut copyNextSampleBuffer];
        if (sample) {
          BOOL ok = [audioWriterIn appendSampleBuffer:sample];
          CFRelease(sample);
          if (!ok) {
            pumpFailed = YES;
            pumpErrCode = writer.error ? static_cast<int32_t>(writer.error.code) : -11;
            [audioWriterIn markAsFinished];
            dispatch_group_leave(group);
            return;
          }
        } else {
          [audioWriterIn markAsFinished];
          dispatch_group_leave(group);
          return;
        }
      }
    }];
  }

  dispatch_group_wait(group, DISPATCH_TIME_FOREVER);

  if (pumpFailed || [reader status] == AVAssetReaderStatusFailed) {
    [reader cancelReading];
    [writer cancelWriting];
    outCode = pumpFailed ? pumpErrCode
        : (reader.error ? static_cast<int32_t>(reader.error.code) : -12);
    return AV_TRANSCODER_ERR_PIPELINE;
  }

  dispatch_semaphore_t finishSem = dispatch_semaphore_create(0);
  __block BOOL writeOk = NO;
  __block int32_t finishErrCode = noErr;

  [writer finishWritingWithCompletionHandler:^{
    writeOk = ([writer status] == AVAssetWriterStatusCompleted);
    if (!writeOk && writer.error) {
      finishErrCode = static_cast<int32_t>(writer.error.code);
    }
    dispatch_semaphore_signal(finishSem);
  }];

  dispatch_semaphore_wait(finishSem, DISPATCH_TIME_FOREVER);

  if (!writeOk) {
    outCode = finishErrCode != noErr ? finishErrCode : -13;
    return AV_TRANSCODER_ERR_PIPELINE;
  }

  outputGuard.Complete();
  return AV_TRANSCODER_OK;
}

// ---------------------------------------------------------------------------
// Standalone audio (MP3 via LAME, AAC/WAV via AudioToolbox)
// ---------------------------------------------------------------------------

const UInt32 kAudioChunkFrames = 4096;

class ExtAudioFileGuard {
 public:
  explicit ExtAudioFileGuard(ExtAudioFileRef ref) : ref_(ref) {}
  ~ExtAudioFileGuard() {
    if (ref_) {
      ExtAudioFileDispose(ref_);
    }
  }

  ExtAudioFileRef get() const { return ref_; }

  OSStatus Close() {
    if (!ref_) {
      return noErr;
    }
    OSStatus status = ExtAudioFileDispose(ref_);
    ref_ = nullptr;
    return status;
  }

 private:
  ExtAudioFileRef ref_;
};

struct LameDeleter {
  void operator()(lame_global_flags* flags) const {
    if (flags) {
      lame_close(flags);
    }
  }
};

using LamePtr = std::unique_ptr<lame_global_flags, LameDeleter>;

BOOL IsSupportedAudioOutput(NSString* outputPath) {
  NSString* ext = LowercaseExtension(outputPath);
  return [ext isEqualToString:@"mp3"] || [ext isEqualToString:@"aac"] ||
         [ext isEqualToString:@"wav"];
}

AudioStreamBasicDescription MakePcmFormat(double sampleRate, UInt32 channels) {
  AudioStreamBasicDescription format = {};
  format.mSampleRate = sampleRate;
  format.mFormatID = kAudioFormatLinearPCM;
  format.mFormatFlags = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked;
  format.mBytesPerPacket = channels * sizeof(int16_t);
  format.mFramesPerPacket = 1;
  format.mBytesPerFrame = channels * sizeof(int16_t);
  format.mChannelsPerFrame = channels;
  format.mBitsPerChannel = 16;
  return format;
}

OSStatus ReadPcm(ExtAudioFileRef input, UInt32 channels,
                 std::vector<int16_t>& pcm, UInt32& frames) {
  AudioBufferList bufferList = {};
  bufferList.mNumberBuffers = 1;
  bufferList.mBuffers[0].mNumberChannels = channels;
  bufferList.mBuffers[0].mDataByteSize =
      static_cast<UInt32>(pcm.size() * sizeof(int16_t));
  bufferList.mBuffers[0].mData = pcm.data();
  frames = kAudioChunkFrames;
  return ExtAudioFileRead(input, &frames, &bufferList);
}

int MapLameVbrQuality(uint32_t quality) {
  // LAME's VBR quality runs from 0 (best) to 9 (smallest).
  const int mapped = 9 - static_cast<int>(
                             std::lround(static_cast<double>(quality) * 9.0 /
                                         100.0));
  return std::clamp(mapped, 0, 9);
}

UInt32 AudioBitrateBps(uint32_t quality) {
  const int kbps = std::clamp(
      static_cast<int>(std::lround(static_cast<double>(quality) * 1.5)), 32,
      256);
  return static_cast<UInt32>(kbps * 1000);
}

UInt32 SelectWavSampleRate(double sourceRate, uint32_t quality) {
  // WAV is uncompressed PCM, so the only way to reduce size is to lower the
  // sample rate (channels and 16-bit depth are preserved). Quality 90+ keeps
  // the source rate; lower values trade fidelity for smaller files.
  double cap = 8000.0;
  if (quality >= 90) {
    cap = 48000.0;
  } else if (quality >= 85) {
    cap = 32000.0;
  } else if (quality >= 70) {
    cap = 22050.0;
  } else if (quality >= 50) {
    cap = 16000.0;
  } else if (quality >= 30) {
    cap = 11025.0;
  }

  if (!(sourceRate > 0.0)) {
    return 44100;
  }
  return static_cast<UInt32>(std::llround(std::min(sourceRate, cap)));
}

int32_t RunAudioTranscode(NSString* inputPath, NSString* outputPath,
                          uint32_t quality, int32_t& outCode) {
  outCode = noErr;
  if (quality == 0) {
    quality = 85;
  }
  quality = std::clamp<uint32_t>(quality, 1, 100);

  if (!IsSupportedAudioOutput(outputPath)) {
    outCode = kParamErr;
    return AV_TRANSCODER_ERR_UNSUPPORTED_CONTAINER;
  }

  NSString* ext = LowercaseExtension(outputPath);
  const BOOL isMp3 = [ext isEqualToString:@"mp3"];
  const BOOL isAac = [ext isEqualToString:@"aac"];
  const BOOL isWav = [ext isEqualToString:@"wav"];

  NSURL* inputUrl = [NSURL fileURLWithPath:inputPath];
  ExtAudioFileRef rawInput = nullptr;
  OSStatus status =
      ExtAudioFileOpenURL((__bridge CFURLRef)inputUrl, &rawInput);
  if (status != noErr || !rawInput) {
    outCode = status;
    return AV_TRANSCODER_ERR_ASSET_LOAD;
  }
  ExtAudioFileGuard input(rawInput);

  AudioStreamBasicDescription fileFormat = {};
  UInt32 formatSize = sizeof(fileFormat);
  status = ExtAudioFileGetProperty(input.get(),
                                   kExtAudioFileProperty_FileDataFormat,
                                   &formatSize, &fileFormat);
  if (status != noErr) {
    outCode = status;
    return AV_TRANSCODER_ERR_READER_INIT;
  }
  if (!(fileFormat.mSampleRate > 0)) {
    outCode = kParamErr;
    return AV_TRANSCODER_ERR_UNSUPPORTED_AUDIO_FORMAT;
  }

  UInt32 channels = fileFormat.mChannelsPerFrame;
  if (channels == 0) {
    channels = 2;
  }
  if (channels > 2) {
    outCode = kParamErr;
    return AV_TRANSCODER_ERR_UNSUPPORTED_AUDIO_FORMAT;
  }

  double sampleRate = fileFormat.mSampleRate;
  if (isWav) {
    sampleRate =
        static_cast<double>(SelectWavSampleRate(fileFormat.mSampleRate, quality));
  } else if (sampleRate < 8000.0 || sampleRate > 48000.0) {
    sampleRate = 44100.0;
  }

  const AudioStreamBasicDescription pcmFormat =
      MakePcmFormat(sampleRate, channels);
  status = ExtAudioFileSetProperty(input.get(),
                                   kExtAudioFileProperty_ClientDataFormat,
                                   sizeof(pcmFormat), &pcmFormat);
  if (status != noErr) {
    outCode = status;
    return AV_TRANSCODER_ERR_STREAM_SETUP;
  }

  const char* outputPathUtf8 = [outputPath UTF8String];
  OutputFileGuard outputGuard(outputPathUtf8 ? outputPathUtf8 : "");

  std::vector<int16_t> pcm(static_cast<size_t>(kAudioChunkFrames) * channels);

  if (isMp3) {
    FILE* file = fopen(outputPath.fileSystemRepresentation, "wb");
    if (!file) {
      outCode = errno;
      return AV_TRANSCODER_ERR_AUDIO_IO;
    }
    std::unique_ptr<FILE, int (*)(FILE*)> fileGuard(file, &fclose);

    LamePtr lame(lame_init());
    if (!lame) {
      outCode = -1;
      return AV_TRANSCODER_ERR_AUDIO_ENCODE;
    }

    const int rate = static_cast<int>(std::llround(sampleRate));
    lame_set_in_samplerate(lame.get(), rate);
    lame_set_out_samplerate(lame.get(), rate);
    lame_set_num_channels(lame.get(), static_cast<int>(channels));
    lame_set_VBR(lame.get(), vbr_default);
    lame_set_VBR_q(lame.get(), MapLameVbrQuality(quality));
    lame_set_quality(lame.get(), 2);
    lame_set_write_id3tag_automatic(lame.get(), 0);
    if (lame_init_params(lame.get()) < 0) {
      outCode = -2;
      return AV_TRANSCODER_ERR_AUDIO_ENCODE;
    }

    std::vector<unsigned char> encoded(
        static_cast<size_t>(kAudioChunkFrames) * channels * 2 + 7200);
    for (;;) {
      UInt32 frames = 0;
      status = ReadPcm(input.get(), channels, pcm, frames);
      if (status != noErr) {
        outCode = status;
        return AV_TRANSCODER_ERR_AUDIO_DECODE;
      }
      if (frames == 0) {
        break;
      }

      const int written = channels == 1
                              ? lame_encode_buffer(
                                    lame.get(), pcm.data(), pcm.data(),
                                    static_cast<int>(frames), encoded.data(),
                                    static_cast<int>(encoded.size()))
                              : lame_encode_buffer_interleaved(
                                    lame.get(), pcm.data(),
                                    static_cast<int>(frames), encoded.data(),
                                    static_cast<int>(encoded.size()));
      if (written < 0) {
        outCode = written;
        return AV_TRANSCODER_ERR_AUDIO_ENCODE;
      }
      if (written > 0 &&
          fwrite(encoded.data(), 1, static_cast<size_t>(written), file) !=
              static_cast<size_t>(written)) {
        outCode = errno;
        return AV_TRANSCODER_ERR_AUDIO_IO;
      }
    }

    const int flushed = lame_encode_flush(
        lame.get(), encoded.data(), static_cast<int>(encoded.size()));
    if (flushed < 0) {
      outCode = flushed;
      return AV_TRANSCODER_ERR_AUDIO_ENCODE;
    }
    if (flushed > 0 &&
        fwrite(encoded.data(), 1, static_cast<size_t>(flushed), file) !=
            static_cast<size_t>(flushed)) {
      outCode = errno;
      return AV_TRANSCODER_ERR_AUDIO_IO;
    }

    // Replace the empty leading frame with the final Xing/Info tag so MP3
    // players can report the correct VBR duration and seek accurately.
    const size_t tagSize =
        lame_get_lametag_frame(lame.get(), encoded.data(), encoded.size());
    if (tagSize > encoded.size()) {
      outCode = -3;
      return AV_TRANSCODER_ERR_AUDIO_ENCODE;
    }
    if (tagSize > 0) {
      if (fseek(file, 0, SEEK_SET) != 0) {
        outCode = errno;
        return AV_TRANSCODER_ERR_AUDIO_IO;
      }
      if (fwrite(encoded.data(), 1, tagSize, file) != tagSize) {
        outCode = errno;
        return AV_TRANSCODER_ERR_AUDIO_IO;
      }
    }

    if (fflush(file) != 0) {
      outCode = errno;
      return AV_TRANSCODER_ERR_AUDIO_IO;
    }

    outputGuard.Complete();
    return AV_TRANSCODER_OK;
  }

  AudioStreamBasicDescription outputFormat = {};
  AudioFileTypeID fileType = kAudioFileWAVEType;
  if (isAac) {
    fileType = kAudioFileAAC_ADTSType;
    outputFormat.mSampleRate = sampleRate;
    outputFormat.mFormatID = kAudioFormatMPEG4AAC;
    outputFormat.mChannelsPerFrame = channels;
    outputFormat.mFramesPerPacket = 1024;
    outputFormat.mBitsPerChannel = 0;
    outputFormat.mBytesPerFrame = 0;
    outputFormat.mBytesPerPacket = 0;
  } else {
    fileType = kAudioFileWAVEType;
    outputFormat = pcmFormat;
  }

  NSURL* outputUrl = [NSURL fileURLWithPath:outputPath];
  ExtAudioFileRef rawOutput = nullptr;
  status = ExtAudioFileCreateWithURL((__bridge CFURLRef)outputUrl, fileType,
                                     &outputFormat, nullptr,
                                     kAudioFileFlags_EraseFile, &rawOutput);
  if (status != noErr || !rawOutput) {
    outCode = status;
    return AV_TRANSCODER_ERR_WRITER_INIT;
  }
  ExtAudioFileGuard output(rawOutput);

  status = ExtAudioFileSetProperty(output.get(),
                                   kExtAudioFileProperty_ClientDataFormat,
                                   sizeof(pcmFormat), &pcmFormat);
  if (status != noErr) {
    outCode = status;
    return AV_TRANSCODER_ERR_STREAM_SETUP;
  }

  if (isAac) {
    AudioConverterRef converter = nullptr;
    UInt32 converterSize = sizeof(converter);
    status = ExtAudioFileGetProperty(output.get(),
                                     kExtAudioFileProperty_AudioConverter,
                                     &converterSize, &converter);
    if (status == noErr && converter) {
      UInt32 bitrate = AudioBitrateBps(quality);
      AudioConverterSetProperty(converter, kAudioConverterEncodeBitRate,
                                sizeof(bitrate), &bitrate);
    }
  }

  for (;;) {
    UInt32 frames = 0;
    status = ReadPcm(input.get(), channels, pcm, frames);
    if (status != noErr) {
      outCode = status;
      return AV_TRANSCODER_ERR_AUDIO_DECODE;
    }
    if (frames == 0) {
      break;
    }

    AudioBufferList bufferList = {};
    bufferList.mNumberBuffers = 1;
    bufferList.mBuffers[0].mNumberChannels = channels;
    bufferList.mBuffers[0].mDataByteSize =
        frames * channels * sizeof(int16_t);
    bufferList.mBuffers[0].mData = pcm.data();

    status = ExtAudioFileWrite(output.get(), frames, &bufferList);
    if (status != noErr) {
      outCode = status;
      return AV_TRANSCODER_ERR_AUDIO_ENCODE;
    }
  }

  status = output.Close();
  if (status != noErr) {
    outCode = status;
    return AV_TRANSCODER_ERR_AUDIO_ENCODE;
  }

  outputGuard.Complete();
  return AV_TRANSCODER_OK;
}

} // namespace

extern "C" int32_t av_transcode_to_h264_mp3(
    const char* input_path_utf8,
    const char* output_path_utf8,
    uint32_t quality,
    int32_t* out_os_status) {
  int32_t code = noErr;
  auto setCode = [&](int32_t c) {
    code = c;
    if (out_os_status) {
      *out_os_status = c;
    }
  };

  if (!input_path_utf8 || !output_path_utf8) {
    setCode(kParamErr);
    return AV_TRANSCODER_ERR_INVALID_ARG;
  }

  @autoreleasepool {
    NSString* inputPath = [NSString stringWithUTF8String:input_path_utf8];
    NSString* outputPath = [NSString stringWithUTF8String:output_path_utf8];
    if (!inputPath || !outputPath) {
      setCode(kParamErr);
      return AV_TRANSCODER_ERR_UTF8_CONVERT;
    }

    int32_t status = RunTranscode(inputPath, outputPath, quality, code);
    setCode(code);
    return status;
  }
}

extern "C" int32_t av_transcode_audio(
    const char* input_path_utf8,
    const char* output_path_utf8,
    uint32_t quality,
    int32_t* out_os_status) {
  int32_t code = noErr;
  auto setCode = [&](int32_t c) {
    code = c;
    if (out_os_status) {
      *out_os_status = c;
    }
  };

  if (!input_path_utf8 || !output_path_utf8) {
    setCode(kParamErr);
    return AV_TRANSCODER_ERR_INVALID_ARG;
  }

  @autoreleasepool {
    NSString* inputPath = [NSString stringWithUTF8String:input_path_utf8];
    NSString* outputPath = [NSString stringWithUTF8String:output_path_utf8];
    if (!inputPath || !outputPath) {
      setCode(kParamErr);
      return AV_TRANSCODER_ERR_UTF8_CONVERT;
    }

    int32_t status = RunAudioTranscode(inputPath, outputPath, quality, code);
    setCode(code);
    return status;
  }
}