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
    sim.runTime(5)

    output.flush()
    output.seek(0)

    logs = output.read()
    print(logs)

    if "API SUMMARY: passed=12 failed=0" not in logs:
        raise AssertionError("Socket API validation failed")

    print("[stream_api] PASS")


if __name__ == "__main__":
    run()