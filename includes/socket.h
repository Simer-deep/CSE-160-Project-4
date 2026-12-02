#ifndef __SOCKET_H__
#define __SOCKET_H__

#include <stdint.h>

enum {
    MAX_NUM_OF_SOCKETS = 3,
    SOCKET_MAX_BACKLOG = 2,
    ROOT_SOCKET_ADDR = 255,
    ROOT_SOCKET_PORT = 255,
    SOCKET_BUFFER_SIZE = 128,
    TRANSPORT_SEND_WINDOW = 48,
    TRANSPORT_MAX_RETRIES = 8,
    TRANSPORT_RTO_MS = 2000,
    TRANSPORT_TIME_WAIT_MS = 20000,
    TRANSPORT_STALL_MS = 60000UL
};

enum socket_state {
    CLOSED,
    LISTEN,
    SYN_SENT,
    SYN_RCVD,
    ESTABLISHED,
    FIN_WAIT_1,
    FIN_WAIT_2,
    CLOSE_WAIT,
    LAST_ACK,
    CLOSING,
    TIME_WAIT
};

enum socket_accept_state {
    ACCEPT_NONE = 0,
    HANDSHAKING,
    READY_TO_ACCEPT,
    ACCEPTED
};

enum socket_result {
    SOCKET_OK = 0,
    SOCKET_WOULD_BLOCK,
    SOCKET_EOF,
    SOCKET_INVALID_FD,
    SOCKET_INVALID_STATE,
    SOCKET_INVALID_ADDRESS,
    SOCKET_ADDRESS_IN_USE,
    SOCKET_NO_RESOURCES,
    SOCKET_CONNECTION_FAILED
};

typedef nx_uint8_t nx_socket_port_t;
typedef uint8_t socket_port_t;

typedef nx_struct socket_addr_t {
    nx_socket_port_t port;
    nx_uint16_t addr;
} socket_addr_t;

typedef uint8_t socket_t;

typedef struct socket_store_t {

    bool inUse;
    enum socket_state state;

    socket_t parentListener;
    enum socket_accept_state acceptState;
    uint8_t backlog;

    uint16_t localAddr;
    socket_port_t localPort;

    uint16_t remoteAddr;
    socket_port_t remotePort;

    uint16_t initialSendSequence;
    uint16_t initialReceiveSequence;
    uint16_t finSequence;

    bool closeRequested;
    bool finSent;
    bool finAcked;
    bool finReceived;

    uint8_t controlRetries;
    uint32_t controlDeadline;
    uint32_t timeWaitDeadline;

    uint8_t sendBuffer[SOCKET_BUFFER_SIZE];

    uint16_t sendUnacked;
    uint16_t sendNext;
    uint16_t sendEnd;

    uint8_t sendHead;
    uint8_t sendUsed;

    uint8_t peerWindow;
    uint8_t sendWindow;

    uint8_t receiveBuffer[SOCKET_BUFFER_SIZE];

    uint16_t receiveNext;

    uint8_t receiveHead;
    uint8_t receiveUsed;

    uint32_t dataDeadline;
    uint8_t dataRetries;
    uint32_t windowDeadline;
    bool retransmitting;
    uint16_t retryOffset;
    uint32_t stallDeadline;
#ifdef EXTRA_CREDIT_CONGESTION
    uint16_t cwnd;
    uint16_t ssthresh;
    uint16_t congestionAckCredit;
#endif    

} socket_store_t;

#endif
