#include "SensorBridge.h"
#include <IOKit/IOKitLib.h>
#include <libkern/OSByteOrder.h>
#include <math.h>
#include <string.h>

static MSSensorAudit audit;
MSSensorAudit MSGetSensorAudit(void) { return audit; }

// AppleSMC user-client layout. Preserve the ABI on both supported architectures.
typedef struct {
    uint32_t key, reserved[6], size, type; // Skip the version and power limits.
    uint8_t attributes[4], result, status, command, padding;
    uint32_t index;
    uint8_t bytes[32];
} Packet;
_Static_assert(offsetof(Packet, size) == 28 && offsetof(Packet, type) == 32, "SMC key info mismatch");
_Static_assert(offsetof(Packet, result) == 40 && offsetof(Packet, command) == 42, "SMC command mismatch");
_Static_assert(sizeof(Packet) == 80 && offsetof(Packet, bytes) == 48, "SMC ABI mismatch");

enum { kSMCMethod = 2, kReadBytes = 5, kReadKeyInfo = 9 };

uint32_t MSOpenSMC(void) {
    audit.smcOpenAttempts++;
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!service) return 0;
    io_connect_t connection = 0;
    kern_return_t result = IOServiceOpen(service, mach_task_self(), 0, &connection);
    IOObjectRelease(service);
    if (result != KERN_SUCCESS || !connection) return 0;
    audit.smcOpens++;
    return connection;
}

void MSCloseSMC(uint32_t connection) {
    if (!connection) return;
    IOServiceClose(connection);
    audit.smcCloses++;
}

static bool call(uint32_t connection, const Packet *in, Packet *out) {
    size_t size = sizeof(*out);
    kern_return_t result = IOConnectCallStructMethod(connection, kSMCMethod, in, sizeof(*in), out, &size);
    return result == KERN_SUCCESS && size == sizeof(*out) && out->result == 0;
}

static bool supported(uint32_t type, size_t size) {
    return (size == sizeof(float) && type == 'flt ')
        || (size == 2 && (type == 'sp78' || type == 'fp88'));
}

bool MSDecodeSMC(uint32_t type, const uint8_t *bytes, size_t size, double *value) {
    if (!bytes || !value || !supported(type, size)) return false;
    if (type == 'flt ') {
        // flt is a native-endian float. The fixed-point formats are big-endian.
        float f;
        memcpy(&f, bytes, sizeof(f));
        if (!isfinite(f)) return false;
        *value = f;
    } else {
        uint16_t raw = (uint16_t)((bytes[0] << 8) | bytes[1]);
        *value = (type == 'sp78' ? (int16_t)raw : raw) / 256.0;
    }
    return true;
}

bool MSReadSMC(uint32_t connection, const char *key, double *value) {
    if (!connection || !key || strnlen(key, 5) != 4 || !value) return false;
    audit.smcReads++;
    Packet in = {.command = kReadKeyInfo}, info = {0}, data = {0};
    memcpy(&in.key, key, sizeof(in.key));
    in.key = OSSwapBigToHostInt32(in.key);
    if (!call(connection, &in, &info) || !supported(info.type, info.size)) return false;
    in.size = info.size;
    in.command = kReadBytes;
    return call(connection, &in, &data) && MSDecodeSMC(info.type, data.bytes, info.size, value);
}
