#include "../../includes/socket.h"

module SocketApiTestP 
{
    uses interface Boot;
    uses interface Transport;
}

implementation 
{

    uint8_t passed = 0;
    uint8_t failed = 0;

    void check(bool condition, char* name)
    {
        if (condition)
        {
            passed++;
            dbg("Project4API", "PASS: %s\n", name);
        }
        else
        {
            failed++;
            dbg("Project4API", "FAIL: %s\n", name);
        }
    }

    event void Boot.booted()
    {
        socket_t fd1, fd2, fd3, fd4, child;
        socket_addr_t addr;
        error_t result;
        uint16_t count;
        uint8_t buffer[8];

        if (TOS_NODE_ID != 3)
            return;

        count = call Transport.read(0, buffer, 8);

        check(count == 0 &&
              call Transport.lastResult() == SOCKET_INVALID_FD,
              "Invalid descriptor");

        fd1 = call Transport.socket();
        fd2 = call Transport.socket();
        fd3 = call Transport.socket();

        check(fd1 != 0 && fd2 != 0 && fd3 != 0 &&
              fd1 != fd2 && fd1 != fd3 && fd2 != fd3,
              "Three independent descriptors");

        fd4 = call Transport.socket();

        check(fd4 == 0 &&
              call Transport.lastResult() == SOCKET_NO_RESOURCES,
              "Descriptor-table exhaustion");

        addr.addr = TOS_NODE_ID;
        addr.port = 41;

        result = call Transport.bind(fd1, &addr);

        check(result == SUCCESS &&
              call Transport.lastResult() == SOCKET_OK,
              "Valid bind");

        result = call Transport.bind(fd2, &addr);

        check(result == FAIL &&
              call Transport.lastResult() == SOCKET_ADDRESS_IN_USE,
              "Occupied-port bind");

        result = call Transport.listenWithBacklog(fd1, 2);

        check(result == SUCCESS &&
              call Transport.lastResult() == SOCKET_OK,
              "Listen with backlog");

        child = call Transport.accept(fd1);

        check(child == 0 &&
              call Transport.lastResult() == SOCKET_WOULD_BLOCK,
              "Accept would-block");

        result = call Transport.close(fd1);

        check(result == SUCCESS, "Close listener");

        result = call Transport.release(fd1);

        check(result == FAIL &&
            call Transport.lastResult() == SOCKET_INVALID_FD,
            "Listener released after close");

        result = call Transport.release(fd2);
        check(result == SUCCESS, "Release second socket");

        result = call Transport.release(fd3);
        check(result == SUCCESS, "Release third socket");

        fd4 = call Transport.socket();

        check(fd4 != 0, "Descriptor reuse");

        if (fd4 != 0)
            call Transport.release(fd4);

        dbg("Project4API",
            "API SUMMARY: passed=%u failed=%u\n",
            passed, failed);
    }

    event void Transport.connectDone(socket_t fd, error_t result)
    {

    }

    event void Transport.acceptDone(socket_t listenFd, socket_t connectedFd)
    {

    }

    event void Transport.closeDone(socket_t fd, error_t result)
    {

    }
}