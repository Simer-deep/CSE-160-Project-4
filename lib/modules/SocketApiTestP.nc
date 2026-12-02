#include "../../includes/socket.h"
#include <Timer.h>

module SocketApiTestP 
{
    uses interface Boot;
    uses interface Transport;
    uses interface Timer<TMilli> as TestTimer;
}

implementation 
{
    uint8_t passed = 0;
    uint8_t failed = 0;

    enum {
        TEST_SETUP = 0,
        TEST_WAIT_CONNECTIONS,
        TEST_ACCEPT,
        TEST_TRANSFER,
        TEST_EOF,
        TEST_FINISHED
    };

    uint8_t testState = TEST_SETUP;

    socket_t listenerFd = 0;
    socket_t clientFd1 = 0;
    socket_t clientFd2 = 0;
    socket_t childFd1 = 0;
    socket_t childFd2 = 0;

    uint8_t readyCount = 0;
    bool client1Connected = FALSE;
    bool client2Connected = FALSE;

    uint8_t testData[4] = {65, 66, 67, 10};

    socket_t eofFd = 0;
    bool eofVerified = FALSE;
    bool testCloseRequested = FALSE;
    uint8_t transferDelay = 0;

    uint8_t bytesSent = 0;
    uint8_t bytesReceived = 0;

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

        if (TOS_NODE_ID == 1 || TOS_NODE_ID == 3)
        {
            call TestTimer.startOneShot(70000);
        }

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

        check(result == SUCCESS &&
            call Transport.lastResult() == SOCKET_OK,
            "Release listener");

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
        if (fd == clientFd1)
        {
            client1Connected = (result == SUCCESS);
            check(client1Connected, "Client 1 connected");
        }
        else if (fd == clientFd2)
        {
            client2Connected = (result == SUCCESS);
            check(client2Connected, "Client 2 connected");
        }
    }

    event void Transport.acceptDone(socket_t listenFd, socket_t connectedFd)
    {
        if (listenFd == listenerFd && listenerFd != 0)
        {
            readyCount++;

            dbg("Project4API",
                "Connection ready: fd=%u readyCount=%u\n",
                connectedFd, readyCount);
        }
    }

    event void Transport.closeDone(socket_t fd, error_t result)
    {

    }

    event void TestTimer.fired()
    {
        socket_addr_t local;
        socket_addr_t remote;
        socket_addr_t peer;
        socket_t extra;
        error_t result;
        uint8_t buffer[8];
        uint16_t count;

        if (testState == TEST_SETUP)
        {
            if (TOS_NODE_ID == 3)
            {
                listenerFd = call Transport.socket();

                local.addr = TOS_NODE_ID;
                local.port = 41;

                result = call Transport.bind(listenerFd, &local);
                check(result == SUCCESS, "Network listener bind");

                result = call Transport.listenWithBacklog(listenerFd, 2);
                check(result == SUCCESS, "Network listener ready");
            }
            else if (TOS_NODE_ID == 1)
            {
                clientFd1 = call Transport.socket();
                clientFd2 = call Transport.socket();

                local.addr = TOS_NODE_ID;

                local.port = 10;
                result = call Transport.bind(clientFd1, &local);
                check(result == SUCCESS, "Client 1 bind");

                local.port = 11;
                result = call Transport.bind(clientFd2, &local);
                check(result == SUCCESS, "Client 2 bind");

                remote.addr = 3;
                remote.port = 41;

                result = call Transport.connect(clientFd1, &remote);
                check(result == SUCCESS, "Client 1 connect request");

                result = call Transport.connect(clientFd2, &remote);
                check(result == SUCCESS, "Client 2 connect request");
            }

            testState = TEST_WAIT_CONNECTIONS;
            call TestTimer.startPeriodic(1000);
            return;
        }

        if (testState == TEST_WAIT_CONNECTIONS)
        {
            if (TOS_NODE_ID == 3 && readyCount >= 2)
            {
                check(readyCount == 2,
                    "Two handshakes completed before accept");

                testState = TEST_ACCEPT;
            }
            else if (TOS_NODE_ID == 1 &&
                    client1Connected && client2Connected)
            {
                testState = TEST_TRANSFER;
            }

            return;
        }

        if (testState == TEST_ACCEPT && TOS_NODE_ID == 3)
        {
            childFd1 = call Transport.accept(listenerFd);
            childFd2 = call Transport.accept(listenerFd);

            check(childFd1 != 0 &&
                childFd2 != 0 &&
                childFd1 != childFd2 &&
                childFd1 != listenerFd &&
                childFd2 != listenerFd,
                "Two distinct accepted descriptors");

            extra = call Transport.accept(listenerFd);

            check(extra == 0 &&
                call Transport.lastResult() == SOCKET_WOULD_BLOCK,
                "Third accept returns would-block");

            count = call Transport.read(childFd1, buffer, 8);

            check(count == 0 &&
                call Transport.lastResult() == SOCKET_WOULD_BLOCK,
                "Empty open socket returns would-block");

            dbg("Project4API",
                "DELAYED ACCEPT SUMMARY: passed=%u failed=%u\n",
                passed, failed);

            if (call Transport.getPeerInfo(childFd1, &local, &peer)
                == SUCCESS && peer.addr == 1 && peer.port == 10)
            {
                eofFd = childFd1;
            }
            else if (call Transport.getPeerInfo(childFd2, &local, &peer)
                    == SUCCESS && peer.addr == 1 && peer.port == 10)
            {
                eofFd = childFd2;
            }

            check(eofFd != 0, "Identify EOF test connection");
            
            testState = TEST_TRANSFER;
        }

        if (testState == TEST_TRANSFER && TOS_NODE_ID == 1)
        {
            if (transferDelay < 10)
            {
                transferDelay++;
                return;
            }

            if (bytesSent < sizeof(testData))
            {
                count = call Transport.write(
                    clientFd1,
                    testData + bytesSent,
                    sizeof(testData) - bytesSent
                );

                bytesSent += count;
            }

            if (bytesSent == sizeof(testData) &&
                !testCloseRequested)
            {
                check(TRUE, "Client queued all test bytes");

                result = call Transport.close(clientFd1);
                check(result == SUCCESS, "Client requested close");

                testCloseRequested = (result == SUCCESS);
                testState = TEST_EOF;
            }

            return;
        }

        if (testState == TEST_TRANSFER && TOS_NODE_ID == 3)
        {
            socket_store_t* conn = call Transport.getSocketState(eofFd);

            if (conn != NULL && conn->finReceived)
            {
                check(conn->receiveUsed == sizeof(testData),
                    "Unread data preserved after FIN");

                testState = TEST_EOF;
            }

            return;
        }

        if (testState == TEST_EOF && TOS_NODE_ID == 3)
        {
            if (bytesReceived < sizeof(testData))
            {
                count = call Transport.read(eofFd, buffer, 2);

                if (count > 0)
                {
                    check(
                        count == 2 &&
                        buffer[0] == testData[bytesReceived] &&
                        buffer[1] == testData[bytesReceived + 1],
                        "Buffered bytes correct after FIN"
                    );

                    bytesReceived += count;
                }

                return;
            }

            count = call Transport.read(eofFd, buffer, 0);

            check(count == 0 &&
                call Transport.lastResult() == SOCKET_OK,
                "Zero-length read does not return EOF");

            count = call Transport.read(eofFd, buffer, 8);

            eofVerified = (count == 0 &&
                call Transport.lastResult() == SOCKET_EOF);

            check(eofVerified, "EOF after buffered data consumed");

            result = call Transport.close(eofFd);
            check(result == SUCCESS, "Server requested close");

            dbg("Project4API",
                "EOF SUMMARY: passed=%u failed=%u\n",
                passed, failed);

            testState = TEST_FINISHED;
            call TestTimer.stop();
        }
    }
}