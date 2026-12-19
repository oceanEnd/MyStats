#ifndef MYSTATS_SENSOR_BRIDGE_H
#define MYSTATS_SENSOR_BRIDGE_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

// Read-only SMC protocol. No key enumeration, writes, fans, or privileged helper.
uint32_t MSOpenSMC(void);
void MSCloseSMC(uint32_t connection);
bool MSReadSMC(uint32_t connection, const char *key, double *value);

// Decode a single payload without opening a device. The type is a big-endian FourCC.
bool MSDecodeSMC(uint32_t type, const uint8_t *bytes, size_t size, double *value);

// The sampling queue owns the bridge and its diagnostic counters.
// Opens count successful connections only. No diagnostics are sent over HTTP.
typedef struct {
    uint64_t smcOpenAttempts, smcOpens, smcCloses, smcReads;
} MSSensorAudit;
MSSensorAudit MSGetSensorAudit(void);

#endif
