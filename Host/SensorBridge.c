#include "SensorBridge.h"
#include <IOKit/IOKitLib.h>
#include <math.h>
#include <string.h>

static MSSensorAudit audit;
MSSensorAudit MSGetSensorAudit(void) { return audit; }

// AppleSMC user-client layout. Preserve the ABI on both supported architectures.
typedef struct { uint8_t major, minor, build, reserved; uint16_t release; } Version;
typedef struct { uint16_t version, length; uint32_t cpu, gpu, memory; } Limits;
typedef struct { uint32_t size, type; uint8_t attributes; } KeyInfo;
typedef struct {
    uint32_t key;
    Version version;
    Limits limits;
    KeyInfo info;
    uint8_t result, status, command;
    uint32_t index;
    uint8_t bytes[32];
} Packet;
_Static_assert(sizeof(Packet) == 80 && offsetof(Packet, bytes) == 48, "SMC ABI mismatch");

enum { kSMCMethod = 2, kReadBytes = 5, kReadKeyInfo = 9 };

static uint32_t code(const char *s) {
    return ((uint32_t)(uint8_t)s[0] << 24) | ((uint32_t)(uint8_t)s[1] << 16)
         | ((uint32_t)(uint8_t)s[2] << 8) | (uint8_t)s[3];
}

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
    return (size == sizeof(float) && type == code("flt "))
        || (size == 2 && (type == code("sp78") || type == code("fp88")));
}

bool MSDecodeSMC(uint32_t type, const uint8_t *bytes, size_t size, double *value) {
    if (!bytes || !value || !supported(type, size)) return false;
    if (type == code("flt ")) {
        // flt is a native-endian float. The fixed-point formats are big-endian.
        float f;
        memcpy(&f, bytes, sizeof(f));
        if (!isfinite(f)) return false;
        *value = f;
    } else {
        uint16_t raw = (uint16_t)((bytes[0] << 8) | bytes[1]);
        *value = (type == code("sp78") ? (int16_t)raw : raw) / 256.0;
    }
    return true;
}

bool MSReadSMC(uint32_t connection, const char *key, double *value) {
    if (!connection || !key || strnlen(key, 5) != 4 || !value) return false;
    audit.smcReads++;
    Packet in = {0}, out = {0};
    in.key = code(key);
    in.command = kReadKeyInfo;
    if (!call(connection, &in, &out)) return false;

    uint32_t type = out.info.type, size = out.info.size;
    if (!supported(type, size)) return false;
    in.info.size = size;
    in.command = kReadBytes;
    memset(&out, 0, sizeof(out));
    return call(connection, &in, &out) && MSDecodeSMC(type, out.bytes, size, value);
}
