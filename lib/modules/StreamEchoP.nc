#include "../../includes/socket.h"
#include "../../includes/stream_echo.h"
#include <Timer.h>
#include <string.h>

module StreamEchoP {
    provides interface StreamEcho;
    uses interface Transport;
    uses interface Timer<TMilli> as EchoTimer;
}

implementation {
    enum { APP_FREE, APP_LISTENER, APP_CLIENT, APP_SERVER };

    typedef struct {
        uint8_t role;
        uint8_t port;
        uint16_t peer;
        uint8_t peerPort;
        uint8_t tag;
        bool connected, started, keepOpen, verified, paused, closing, failed;
        uint16_t length, sent, checked;
        uint8_t pending[STREAM_SERVER_CHUNK];
        uint8_t pendingLen, pendingPos;
        uint16_t lineBytes;
        uint32_t received, echoed;
    } connection_t;

    connection_t connections[MAX_NUM_OF_SOCKETS + 1];
    socket_t first = 1;

    bool valid(socket_t fd) {
        return fd > 0 && fd <= MAX_NUM_OF_SOCKETS;
    }

    void clear(socket_t fd) {
        memset(&connections[fd], 0, sizeof(connection_t));
    }

    void startTimer() {
        if (!call EchoTimer.isRunning())
            call EchoTimer.startPeriodic(STREAM_SERVICE_MS);
    }

    socket_t findClient(uint8_t port) {
        socket_t fd;
        for (fd = 1; fd <= MAX_NUM_OF_SOCKETS; fd++) {
            if (connections[fd].role == APP_CLIENT && connections[fd].port == port)
                return fd;
        }
        return 0;
    }

    void report(socket_t fd, char* action, uint16_t requested, uint16_t count) {
        connection_t* c = &connections[fd];
        dbg("Project4App", "t=%lu node=%u fd=%u tuple=%u:%u->%u:%u %s requested=%u count=%u tag=%u\n",
            (unsigned long)call EchoTimer.getNow(), TOS_NODE_ID, fd,
            TOS_NODE_ID, c->port, c->peer, c->peerPort, action, requested, count, c->tag);
    }

    error_t closeConnection(socket_t fd) {
        if (call Transport.close(fd) != SUCCESS)
            return FAIL;
        connections[fd].closing = TRUE;
        return SUCCESS;
    }

    void fail(socket_t fd) {
        connection_t* c = &connections[fd];
        if (!c->failed)
            report(fd, "FAIL", 0, 0);
        c->failed = TRUE;
        if (!c->closing && c->connected)
            closeConnection(fd);
    }

    command bool StreamEcho.owns(socket_t fd) {
        return valid(fd) && connections[fd].role != APP_FREE;
    }

    command error_t StreamEcho.startServer(uint8_t port) {
        socket_addr_t addr;
        socket_t fd = call Transport.socket();
        if (!valid(fd)) return FAIL;
        addr.addr = TOS_NODE_ID;
        addr.port = port;
        if (call Transport.bind(fd, &addr) != SUCCESS || call Transport.listen(fd) != SUCCESS) {
            call Transport.release(fd);
            return FAIL;
        }
        clear(fd);
        connections[fd].role = APP_LISTENER;
        connections[fd].port = port;
        report(fd, "LISTEN", 0, 0);
        startTimer();
        return SUCCESS;
    }

    command error_t StreamEcho.prepareClient(uint8_t port, uint16_t server,
        uint8_t serverPort, uint8_t tag, bool keepOpen) {
        socket_addr_t addr;
        socket_t fd;
        connection_t* c;
        if (findClient(port)) return FAIL;
        fd = call Transport.socket();
        if (!valid(fd)) return FAIL;
        addr.addr = TOS_NODE_ID;
        addr.port = port;
        if (call Transport.bind(fd, &addr) != SUCCESS) {
            call Transport.release(fd);
            return FAIL;
        }
        clear(fd);
        c = &connections[fd];
        c->role = APP_CLIENT;
        c->port = port;
        c->peer = server;
        c->peerPort = serverPort;
        c->tag = tag;
        c->length = STREAM_MESSAGE_LEN;
        c->keepOpen = keepOpen;
        addr.addr = server;
        addr.port = serverPort;
        if (call Transport.connect(fd, &addr) != SUCCESS) {
            clear(fd);
            call Transport.release(fd);
            return FAIL;
        }
        startTimer();
        return SUCCESS;
    }

    command error_t StreamEcho.start(uint8_t port) {
        socket_t fd = findClient(port);
        if (!fd || connections[fd].started || connections[fd].closing || connections[fd].failed)
            return FAIL;
        connections[fd].started = TRUE;
        report(fd, "START", 0, 0);
        return SUCCESS;
    }

    command error_t StreamEcho.pause(uint8_t port, uint16_t peer, uint8_t peerPort, bool paused) {
        socket_t fd;
        for (fd = 1; fd <= MAX_NUM_OF_SOCKETS; fd++) {
            connection_t* c = &connections[fd];
            if (c->role == APP_SERVER && c->port == port && c->peer == peer && c->peerPort == peerPort && !c->closing) {
                c->paused = paused;
                report(fd, paused ? "PAUSE" : "RESUME", 0, 0);
                return SUCCESS;
            }
        }
        return FAIL;
    }

    command error_t StreamEcho.nextMessage(uint8_t port, uint8_t tag, bool keepOpen) {
        socket_t fd = findClient(port);
        connection_t* c;
        if (!fd) return FAIL;
        c = &connections[fd];
        if (!c->verified || c->closing || c->failed) return FAIL;
        c->tag = tag;
        c->length = STREAM_SHORT_LEN;
        c->sent = 0;
        c->checked = 0;
        c->verified = FALSE;
        c->keepOpen = keepOpen;
        report(fd, "START", 0, 0);
        return SUCCESS;
    }

    command error_t StreamEcho.closeClient(uint8_t port) {
        socket_t fd = findClient(port);
        if (!fd || !connections[fd].verified || connections[fd].closing || connections[fd].failed)
            return FAIL;
        return closeConnection(fd);
    }

    void acceptClient(socket_t fd) {
        socket_addr_t local, remote;
        connection_t* c;
        socket_t child = call Transport.accept(fd);
        if (!child) {
            if (call Transport.lastResult() != SOCKET_WOULD_BLOCK)
                report(fd, "FAIL", 0, 0);
            return;
        }
        if (!valid(child) || connections[child].role != APP_FREE) {
            report(fd, "FAIL", 0, 0);
            return;
        }
        clear(child);
        c = &connections[child];
        c->role = APP_SERVER;
        c->connected = TRUE;
        c->port = connections[fd].port;
        if (call Transport.getPeerInfo(child, &local, &remote) != SUCCESS) {
            fail(child);
            return;
        }
        c->port = local.port;
        c->peer = remote.addr;
        c->peerPort = remote.port;
        report(child, "ACCEPT", 0, 0);
    }

    void runClient(socket_t fd) {
        connection_t* c = &connections[fd];
        uint8_t out[STREAM_WRITE_CHUNK], in[STREAM_READ_CHUNK];
        uint16_t n, count, i;
        uint8_t attempt;
        if (!c->connected || !c->started || c->failed) return;
        for (attempt = 0; attempt < 5 && !c->closing && c->sent < c->length; attempt++) {
            n = c->length - c->sent;
            if (n > sizeof(out)) n = sizeof(out);
            for (i = 0; i < n; i++)
                out[i] = streamExpectedByte(c->tag, c->sent + i, c->length);
            count = call Transport.write(fd, out, n);
            if (count > n || (!count && call Transport.lastResult() != SOCKET_WOULD_BLOCK)) {
                fail(fd);
                return;
            }
            c->sent += count;
            if (count) report(fd, "WRITE", n, count);
            if (count < n) break;
        }
        count = call Transport.read(fd, in, sizeof(in));
        if (count > sizeof(in)) {
            fail(fd);
            return;
        }
        if (!count) {
            if (call Transport.lastResult() == SOCKET_EOF) {
                if (!c->verified) fail(fd);
                else if (!c->closing) {
                    closeConnection(fd);
                    c->closing = TRUE;
                }
            } else if (call Transport.lastResult() != SOCKET_WOULD_BLOCK) {
                fail(fd);
            }
            return;
        }
        for (i = 0; i < count; i++) {
            if (c->checked >= c->length || in[i] != streamExpectedByte(c->tag, c->checked, c->length)) {
                fail(fd);
                return;
            }
            c->checked++;
        }
        report(fd, "ECHO_READ", sizeof(in), count);
        if (!c->verified && c->sent == c->length && c->checked == c->length) {
            c->verified = TRUE;
            report(fd, "ECHO_OK", c->length, c->checked);
            if (!c->keepOpen && closeConnection(fd) != SUCCESS)
                fail(fd);
        }
    }

    void runServer(socket_t fd) {
        connection_t* c = &connections[fd];
        uint16_t n, count, i;
        char text[STREAM_SERVER_CHUNK * 2 + 1];
        uint8_t pos = 0;
        if (c->failed || c->closing) return;
        if (c->pendingPos < c->pendingLen) {
            n = c->pendingLen - c->pendingPos;
            count = call Transport.write(fd, c->pending + c->pendingPos, n);
            if (count > n || (!count && call Transport.lastResult() != SOCKET_WOULD_BLOCK)) {
                fail(fd);
                return;
            }
            c->pendingPos += count;
            c->echoed += count;
            if (count) report(fd, "ECHO_WRITE", n, count);
            if (count < n) return;
            c->pendingLen = 0;
            c->pendingPos = 0;
        }
        if (c->paused) return;
        count = call Transport.read(fd, c->pending, sizeof(c->pending));
        if (count > sizeof(c->pending)) {
            fail(fd);
            return;
        }
        if (!count) {
            if (call Transport.lastResult() == SOCKET_EOF) {
                if (c->lineBytes) fail(fd);
                else {
                    report(fd, "EOF", 0, 0);
                    closeConnection(fd);
                    c->closing = TRUE;
                }
            } else if (call Transport.lastResult() != SOCKET_WOULD_BLOCK) {
                fail(fd);
            }
            return;
        }
        c->pendingLen = count;
        c->received += count;
        for (i = 0; i < count; i++) {
            uint8_t b = c->pending[i];
            if (b != '\n' && (b < 32 || b > 126)) {
                fail(fd);
                return;
            }
            if (b == '\n') {
                text[pos++] = '\\';
                text[pos++] = 'n';
            } else text[pos++] = (char)b;
            c->lineBytes++;
            if (b == '\n') {
                report(fd, "LINE", 0, c->lineBytes);
                c->lineBytes = 0;
            }
        }
        text[pos] = 0;
        dbg("Project4App", "t=%lu node=%u fd=%u tuple=%u:%u->%u:%u TEXT count=%u %s\n",
            (unsigned long)call EchoTimer.getNow(), TOS_NODE_ID, fd,
            TOS_NODE_ID, c->port, c->peer, c->peerPort, count, text);
        report(fd, "READ", sizeof(c->pending), count);
    }

    event void EchoTimer.fired() {
        socket_t fd, i;
        bool active = FALSE;
        for (i = 0; i < MAX_NUM_OF_SOCKETS; i++) {
            fd = 1 + (first - 1 + i) % MAX_NUM_OF_SOCKETS;
            if (connections[fd].role == APP_LISTENER) acceptClient(fd);
            else if (connections[fd].role == APP_CLIENT) runClient(fd);
            else if (connections[fd].role == APP_SERVER) runServer(fd);
            if (connections[fd].role != APP_FREE) active = TRUE;
        }
        first = 1 + first % MAX_NUM_OF_SOCKETS;
        if (!active) call EchoTimer.stop();
    }

    command void StreamEcho.connected(socket_t fd, error_t result) {
        if (!valid(fd) || connections[fd].role != APP_CLIENT) return;
        if (result != SUCCESS) {
            report(fd, "FAIL", 0, 0);
            clear(fd);
            call Transport.release(fd);
            return;
        }
        connections[fd].connected = TRUE;
        report(fd, "ESTABLISHED", 0, 0);
    }

    command void StreamEcho.closed(socket_t fd, error_t result) {
        connection_t* c;
        if (!valid(fd) || connections[fd].role == APP_FREE) return;
        c = &connections[fd];
        if (result == SUCCESS && !c->failed &&
            ((c->role == APP_CLIENT && c->verified) ||
             (c->role == APP_SERVER && c->received == c->echoed && !c->lineBytes))) {
            report(fd, "CLOSE_OK", 0, 0);
            dbg("Project4App", "t=%lu node=%u fd=%u tuple=%u:%u->%u:%u SUMMARY sent=%lu received=%lu\n",
                (unsigned long)call EchoTimer.getNow(), TOS_NODE_ID, fd,
                TOS_NODE_ID, c->port, c->peer, c->peerPort,
                (unsigned long)(c->role == APP_CLIENT ? c->sent : c->echoed),
                (unsigned long)(c->role == APP_CLIENT ? c->checked : c->received));
        } else report(fd, "FAIL", 0, 0);
        clear(fd);
        call Transport.release(fd);
    }

    event void Transport.connectDone(socket_t fd, error_t result) {}
    event void Transport.acceptDone(socket_t listener, socket_t child) {}
    event void Transport.closeDone(socket_t fd, error_t result) {}
}
