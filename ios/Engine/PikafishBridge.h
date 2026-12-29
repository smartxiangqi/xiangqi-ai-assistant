#ifndef PIKAFISH_BRIDGE_H
#define PIKAFISH_BRIDGE_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef void *PikaEngineHandle;

/// Starts an in-process Pikafish UCI loop and selects the supplied NNUE file.
/// Returns NULL if the engine could not be started.
PikaEngineHandle pika_engine_create(const char *network_path);

/// Enqueues one UCI command. Returns 1 on success, 0 if the engine is closed.
int32_t pika_engine_write_line(PikaEngineHandle handle, const char *line);

/// Reads one complete output line. Returns NULL on timeout or shutdown.
/// The returned string must be released with pika_engine_free_string.
char *pika_engine_read_line(PikaEngineHandle handle, int32_t timeout_ms);
void pika_engine_free_string(char *line);

/// Sends quit and joins the engine thread.
void pika_engine_destroy(PikaEngineHandle handle);

#ifdef __cplusplus
}
#endif

#endif
