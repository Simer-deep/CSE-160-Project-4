from __future__ import print_function

import re
import tempfile

from TestSim import TestSim


class StreamCase:
    def __init__(self, clients):
        self.clients = clients
        self.sim = TestSim(seed=1)
        self.app = tempfile.TemporaryFile(mode="w+")
        self.net = tempfile.TemporaryFile(mode="w+")
        self.sim.addChannel("Project4App", self.app)
        self.sim.addChannel("Project3TGen", self.net)
        self.sim.addChannel("routing", self.net)
        self.sim.loadTopo("stream-star.topo")
        self.sim.loadNoise("no_noise.txt")
        self.sim.bootAll()
        self.sim.runTime(65)
        for node, port, server, serverPort, tag in clients:
            self.sim.ping(node, server, "route")
            self.sim.runTime(3)
            self.check("Node %d received PING REPLY from Node %d," % (node, server) in self.text(self.net),
                       "Missing routed ping reply")
        for server, port in sorted(set((x[2], x[3]) for x in clients)):
            self.sim.cmdStreamServer(server, port)
            self.sim.runTime(1)

    def text(self, file):
        file.flush()
        file.seek(0)
        result = file.read()
        file.seek(0, 2)
        return result

    def events(self):
        pattern = (r"t=(\d+) node=(\d+) fd=(\d+) tuple=(\d+:\d+->\d+:\d+) "
                   r"(\w+) requested=(\d+) count=(\d+) tag=(\d+)")
        return [(int(t), int(node), int(fd), pair, action, int(req), int(n), int(tag))
                for t, node, fd, pair, action, req, n, tag in re.findall(pattern, self.text(self.app))]

    def check(self, condition, message):
        if not condition:
            raise AssertionError(message)

    def pair(self, client, reverse=False):
        node, port, server, serverPort, tag = client
        if reverse:
            return "%d:%d->%d:%d" % (server, serverPort, node, port)
        return "%d:%d->%d:%d" % (node, port, server, serverPort)

    def matches(self, client, action, reverse=False, tag=None, count=None):
        return [e for e in self.events() if e[3] == self.pair(client, reverse)
                and e[4] == action and (tag is None or e[7] == tag)
                and (count is None or e[6] == count)]

    def wait(self, condition, timeout, message):
        for unused in range(timeout + 1):
            self.check(not any(e[4] == "FAIL" for e in self.events()), "Application reported failure")
            self.check("STREAM_CMD_FAIL" not in self.text(self.app), "Stream command failed")
            if condition():
                return
            if unused < timeout:
                self.sim.runTime(1)
        raise AssertionError(message)

    def prepare(self, keepOpen=()):
        for client in self.clients:
            node, port, server, serverPort, tag = client
            self.sim.cmdStreamClient(node, port, server, serverPort, tag, client in keepOpen)
            self.sim.runTime(1)
        self.wait(lambda: all(self.matches(c, "ESTABLISHED") and self.matches(c, "ACCEPT", True)
                              for c in self.clients), 45, "Both sockets did not establish and accept")
        accepted = [(e[1], e[2]) for c in self.clients for e in self.matches(c, "ACCEPT", True)]
        self.check(len(accepted) == len(self.clients) and len(set(accepted)) == len(self.clients),
                   "Accepted descriptors were not independent")

    def start(self):
        for node, port, server, serverPort, tag in self.clients:
            self.sim.cmdStreamStart(node, port)
        self.sim.runTime(1)

    def echo(self, client, count=256, tag=None):
        return bool(self.matches(client, "ECHO_OK", tag=client[4] if tag is None else tag, count=count))

    def closed(self, client, tag=None):
        return bool(self.matches(client, "CLOSE_OK", tag=tag) and self.matches(client, "CLOSE_OK", True))

    def verify(self, client, count=256, tag=None):
        self.check(self.echo(client, count, tag), "Echo did not match for " + self.pair(client))
        self.check(bool(self.matches(client, "LINE", True, count=count)), "Missing server message boundary")

    def overlap(self):
        firstDone = min(self.events().index(self.matches(c, "ECHO_OK", tag=c[4])[0]) for c in self.clients)
        events = self.events()[:firstDone]
        for c in self.clients:
            self.check(any(e[3] == self.pair(c) and e[4] == "WRITE" and e[6] > 0 for e in events),
                       "Connections did not overlap")
        allEvents = self.events()
        firstStart = next(i for i, e in enumerate(allEvents) if e[4] == "START")
        self.check(all(allEvents.index(e) < firstStart
                       for c in self.clients for e in self.matches(c, "ESTABLISHED", tag=c[4])),
                   "A client started before both were established")

    def finish(self):
        self.check(not any(e[4] == "FAIL" for e in self.events()), "Application reported failure")
        self.check("STREAM_CMD_FAIL" not in self.text(self.app), "Stream command failed")
        print(self.text(self.app).rstrip())
        self.app.close()
        self.net.close()


def runScenario(clients):
    case = StreamCase(clients)
    case.prepare()
    case.start()
    case.wait(lambda: all(case.echo(c) for c in clients), 120, "Missing validated echoes")
    case.overlap()
    case.wait(lambda: all(case.closed(c) for c in clients), 90, "Missing graceful close")
    for c in clients:
        case.verify(c)
    case.check(any(e[4] == "WRITE" and e[5] > e[6] > 0 for e in case.events()),
               "No positive partial write observed")
    case.finish()
