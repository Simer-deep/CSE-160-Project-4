#include "../../includes/socket.h"

interface StreamEcho {
    command bool owns(socket_t fd);
    command error_t startServer(uint8_t port);
    command error_t prepareClient(uint8_t port, uint16_t server, uint8_t serverPort,
        uint8_t tag, bool keepOpen);
    command error_t start(uint8_t port);
    command error_t pause(uint8_t port, uint16_t peer, uint8_t peerPort, bool paused);
    command error_t nextMessage(uint8_t port, uint8_t tag, bool keepOpen);
    command error_t closeClient(uint8_t port);
    command void connected(socket_t fd, error_t result);
    command void closed(socket_t fd, error_t result);
}
