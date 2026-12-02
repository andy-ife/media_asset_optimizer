#ifndef MEDIA_CORE_H
#define MEDIA_CORE_H

#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

#if defined(_WIN32) || defined(_WIN64)
#if defined(MEDIA_CORE_BUILD_DLL)
#define MEDIA_CORE_API __declspec(dllexport)
#else
#define MEDIA_CORE_API __declspec(dllimport)
#endif
#elif defined(__APPLE__)
#define MEDIA_CORE_API __attribute__((visibility("default")))
#else
#define MEDIA_CORE_API
#endif

  typedef enum MediaCoreStatus
  {
    MEDIA_CORE_OK = 0,
    MEDIA_CORE_ERR_INVALID_ARG = 1,
    MEDIA_CORE_ERR_UTF8_CONVERT = 2,
    MEDIA_CORE_ERR_UNSUPPORTED_CONTAINER = 3,
    MEDIA_CORE_ERR_UNSUPPORTED_CODEC = 4,
    MEDIA_CORE_ERR_DEMUX = 5,
    MEDIA_CORE_ERR_VIDEO = 6,
    MEDIA_CORE_ERR_AUDIO = 7,
    MEDIA_CORE_ERR_MUXER = 8,
    MEDIA_CORE_ERR_PIPELINE = 9,
    MEDIA_CORE_ERR_OUT_OF_MEMORY = 10,
    MEDIA_CORE_ERR_IO = 11
  } MediaCoreStatus;

  /**
   * Re-encodes a WebM file, keeping the WebM container.
   *
   * Supported input streams:
   *   - video: VP9 (V_VP9)
   *   - audio: Opus (A_OPUS)
   *
   * Video is decoded with libvpx and re-encoded as VP9. Audio is decoded with
   * libopus and re-encoded as Opus at 48 kHz. The result is written to
   * `output_path_utf8`, which must end in `.webm`.
   *
   * @param input_path_utf8   Null-terminated UTF-8 path to the input `.webm`.
   * @param output_path_utf8  Null-terminated UTF-8 path for the output `.webm`.
   * @param quality           Quality level in [1..100] (defaults to 85 if 0).
   * @param out_code          Optional pointer to receive a detail code (the
   *                          failing library error, or 0 on success).
   * @return                  MEDIA_CORE_OK (0) on success, non-zero otherwise.
   */
  MEDIA_CORE_API int32_t media_core_transcode_webm(
      const char *input_path_utf8,
      const char *output_path_utf8,
      uint32_t quality,
      int32_t *out_code);

  /**
   * Re-encodes an Ogg Vorbis file, keeping the Ogg container.
   *
   * The input is decoded with libvorbisfile and re-encoded as Vorbis with
   * libvorbisenc. Sample rate and channel count are preserved (1-2 channels).
   * The result is written to `output_path_utf8`, which must end in `.ogg`.
   *
   * @param input_path_utf8   Null-terminated UTF-8 path to the input `.ogg`.
   * @param output_path_utf8  Null-terminated UTF-8 path for the output `.ogg`.
   * @param quality           Quality level in [1..100] (defaults to 85 if 0).
   * @param out_code          Optional pointer to receive a detail code (the
   *                          failing library error, or 0 on success).
   * @return                  MEDIA_CORE_OK (0) on success, non-zero otherwise.
   */
  MEDIA_CORE_API int32_t media_core_transcode_ogg(
      const char *input_path_utf8,
      const char *output_path_utf8,
      uint32_t quality,
      int32_t *out_code);

#ifdef __cplusplus
}
#endif

#endif // MEDIA_CORE_H
