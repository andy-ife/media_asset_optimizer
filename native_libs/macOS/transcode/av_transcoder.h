#ifndef AV_TRANSCODER_H
#define AV_TRANSCODER_H

#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

#if defined(__APPLE__)
#define AV_TRANSCODER_API __attribute__((visibility("default")))
#else
#define AV_TRANSCODER_API
#endif

  typedef enum AvTranscodeStatus
  {
    AV_TRANSCODER_OK = 0,
    AV_TRANSCODER_ERR_INVALID_ARG = 1,
    AV_TRANSCODER_ERR_UTF8_CONVERT = 2,
    AV_TRANSCODER_ERR_ASSET_LOAD = 3,
    AV_TRANSCODER_ERR_READER_INIT = 4,
    AV_TRANSCODER_ERR_WRITER_INIT = 5,
    AV_TRANSCODER_ERR_STREAM_SETUP = 6,
    AV_TRANSCODER_ERR_PIPELINE = 7,
    AV_TRANSCODER_ERR_UNSUPPORTED_AUDIO_ONLY = 8,
    AV_TRANSCODER_ERR_UNSUPPORTED_CONTAINER = 9,
    AV_TRANSCODER_ERR_UNSUPPORTED_AUDIO_FORMAT = 10,
    AV_TRANSCODER_ERR_AUDIO_DECODE = 11,
    AV_TRANSCODER_ERR_AUDIO_ENCODE = 12,
    AV_TRANSCODER_ERR_AUDIO_IO = 13
  } AvTranscodeStatus;

  /**
   * Transcodes a video file on macOS to H.264 video with AAC audio.
   * Standalone audio is handled by av_transcode_audio instead.
   * Supported output extensions are .mp4, .m4v and .mov.
   *
   * @param input_path_utf8   Null-terminated UTF-8 path to the input media file.
   * @param output_path_utf8  Null-terminated UTF-8 path for the output media file.
   * @param quality     Quality level in [1..100] (defaults to 85 if 0).
   * @param out_os_status     Optional pointer to receive an OSStatus / error code.
   * @return                  AV_TRANSCODER_OK (0) on success, non-zero otherwise.
   */
  AV_TRANSCODER_API int32_t av_transcode_to_h264_mp3(
      const char *input_path_utf8,
      const char *output_path_utf8,
      uint32_t quality,
      int32_t *out_os_status);

  /**
   * Re-encodes a standalone audio file on macOS, keeping the input container.
   *
   * Supported output extensions:
   *   - .mp3  LAME (MPEG-1 Layer III)
   *   - .aac  AudioToolbox (raw ADTS AAC)
   *   - .wav  AudioToolbox (16-bit PCM; sample rate capped by quality)
   *
   * Ogg Vorbis is handled by the shared media core instead. Input decoding is
   * done with ExtAudioFile, so MP3, AAC/ADTS, M4A and WAV inputs are accepted.
   * Channel count is preserved (1-2 channels). MP3/AAC keep the source sample
   * rate; WAV is capped by quality (90+: source rate up to 48 kHz, 85-89:
   * 32 kHz, 70-84: 22.05 kHz, 50-69: 16 kHz, 30-49: 11.025 kHz, below 30:
   * 8 kHz).
   *
   * @param input_path_utf8   Null-terminated UTF-8 path to the input audio file.
   * @param output_path_utf8  Null-terminated UTF-8 path for the output audio file.
   * @param quality           Quality level in [1..100] (defaults to 85 if 0).
   * @param out_os_status     Optional pointer to receive an OSStatus / error code.
   * @return                  AV_TRANSCODER_OK (0) on success, non-zero otherwise.
   */
  AV_TRANSCODER_API int32_t av_transcode_audio(
      const char *input_path_utf8,
      const char *output_path_utf8,
      uint32_t quality,
      int32_t *out_os_status);

#ifdef __cplusplus
}
#endif

#endif // AV_TRANSCODER_H