
#ifndef STREAM_ECHO_H
#define STREAM_ECHO_H

#include <stdint.h>

enum {
    STREAM_MESSAGE_LEN = 256,
    STREAM_SHORT_LEN = 32,
    STREAM_WRITE_CHUNK = 31,
    STREAM_READ_CHUNK = 19,
    STREAM_SERVER_CHUNK = 7,
    STREAM_SERVICE_MS = 100
};

static inline uint8_t streamExpectedByte(
    uint8_t tag, uint16_t offset, uint16_t length)
{
    if (offset == length - 1)
        return '\n';

    if (offset == 0)
        return 'T';

    if (offset == 1)
        return '0' + tag / 100;

    if (offset == 2)
        return '0' + (tag / 10) % 10;

    if (offset == 3)
        return '0' + tag % 10;

    if (offset == 4)
        return ':';

    return 'A' + ((offset + tag) % 26);
}

#endif
