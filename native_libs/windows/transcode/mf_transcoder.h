#ifndef MF_TRANSCODER_H
#define MF_TRANSCODER_H

#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

#if defined(_WIN32) || defined(_WIN64)
#if defined(MF_TRANSCODER_BUILD_DLL)
#define MF_TRANSCODER_API __declspec(dllexport)
#else
#define MF_TRANSCODER_API __declspec(dllimport)
#endif
#else
#define MF_TRANSCODER_API
#endif

  typedef enum MfTranscodeStatus
  {
    MF_TRANSCODE_OK = 0,
    MF_TRANSCODE_ERR_INVALID_ARG = 1,
    MF_TRANSCODE_ERR_UTF8_CONVERT = 2,
    MF_TRANSCODE_ERR_COM_INIT = 3,
    MF_TRANSCODE_ERR_MF_STARTUP = 4,
    MF_TRANSCODE_ERR_SOURCE_READER = 5,
    MF_TRANSCODE_ERR_SINK_WRITER = 6,
    MF_TRANSCODE_ERR_MEDIA_TYPE = 7,
    MF_TRANSCODE_ERR_STREAM_SETUP = 8,
    MF_TRANSCODE_ERR_PIPELINE = 9,
    MF_TRANSCODE_ERR_UNSUPPORTED_CONTAINER = 10,
    MF_TRANSCODE_ERR_UNSUPPORTED_AUDIO_FORMAT = 11,
    MF_TRANSCODE_ERR_AUDIO_DECODE = 12,
    MF_TRANSCODE_ERR_AUDIO_ENCODE = 13,
    MF_TRANSCODE_ERR_AUDIO_IO = 14
  } MfTranscodeStatus;

  /**
   * Transcodes a media file using Windows Media Foundation.
   *
   * Video outputs (.mp4/.m4v/.mov/.3gp/.3g2) use H.264 High profile video and
   * MP3 audio.
   * Audio-only outputs use:
   *  - .mp3/.m4a: MP3 (128 kbps, 44100 Hz, 16-bit)
   *  - .aac: raw ADTS AAC (96/128/160/192 kbps, 44100 or 48000 Hz, 16-bit)
   *  - .wav: 16-bit PCM WAV with the sample rate capped by quality
   *          (90+: source rate up to 48 kHz, 85-89: 32 kHz,
   *          70-84: 22.05 kHz, 50-69: 16 kHz, 30-49: 11.025 kHz,
   *          below 30: 8 kHz)
   *
   * @param input_path_utf8   Null-terminated UTF-8 path to the input media file.
   * @param output_path_utf8  Null-terminated UTF-8 path for the output media file.
   * @param quality     Quality level in [1..100] (defaults to 85 if <= 0).
   * @param out_hresult       Optional pointer to receive the last failing HRESULT.
   * @return                  MF_TRANSCODE_OK (0) on success, non-zero error code otherwise.
   */
  MF_TRANSCODER_API int32_t mf_transcode_to_h264_mp3(
      const char *input_path_utf8,
      const char *output_path_utf8,
      uint32_t quality,
      int32_t *out_hresult);

#ifdef __cplusplus
}
#endif

#endif // MF_TRANSCODER_H