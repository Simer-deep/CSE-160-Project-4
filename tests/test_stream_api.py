from __future__ import print_function

import os
import sys
import tempfile

sys.path.insert(0, os.path.dirname(
    os.path.dirname(os.path.abspath(__file__))))

from TestSim import TestSim

def run():
    sim = TestSim(seed=1)
    output = tempfile.TemporaryFile(mode="w+")

    sim.addChannel("Project4API", output)

    sim.loadTopo("stream-star.topo")
    sim.loadNoise("no_noise.txt")
    sim.bootAll()
    sim.runTime(180)

    output.flush()
    output.seek(0)

    logs = output.read()
    print(logs)

    if "API SUMMARY: passed=12 failed=0" not in logs:
        raise AssertionError("Socket API validation failed")

    required = [
        "PASS: Client 1 connected",
        "PASS: Client 2 connected",
        "PASS: Two handshakes completed before accept",
        "PASS: Two distinct accepted descriptors",
        "PASS: Third accept returns would-block",
        "PASS: Empty open socket returns would-block",
        "PASS: Identify EOF test connection",
        "PASS: Client queued all test bytes",
        "PASS: Client requested close",
        "PASS: Unread data preserved after FIN",
        "PASS: Buffered bytes correct after FIN",
        "PASS: Zero-length read does not return EOF",
        "PASS: EOF after buffered data consumed",
        "PASS: Server requested close"
    ]

    for message in required:
        if message not in logs:
            raise AssertionError("Missing API result: " + message)

    if "FAIL:" in logs:
        raise AssertionError("Network API validation failed")

    print("[stream_api] PASS")


if __name__ == "__main__":
    run()