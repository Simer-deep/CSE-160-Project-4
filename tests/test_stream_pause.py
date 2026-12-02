from stream_common import StreamCase

def run():
    slow = (1, 10, 3, 41, 7)
    fast = (4, 10, 3, 41, 8)
    case = StreamCase([slow, fast])
    sim = case.sim
    case.prepare()
    sim.cmdStreamPause(3, 41, 1, 10)
    case.wait(lambda: bool(case.matches(slow, "PAUSE", True)), 5, "Pause failed")
    case.start()
    start = sim.seconds()

    def full():
        return any("conn=" + case.pair(slow, True) in line and " wnd=0 " in line
                   for line in case.text(case.net).splitlines())

    try:
        case.wait(full, 60, "Paused receive window did not fill")
    except AssertionError:
        print(case.text(case.app))
        for line in case.text(case.net).splitlines():
            if "conn=3:41->1:10" in line:
                print(line)
        raise
    case.wait(lambda: case.echo(fast) and case.closed(fast),
              120, "Other connection could not finish")
    case.check(not case.echo(slow), "Paused connection completed without resume")
    print("Paused connection reached zero window; other connection finished.")
    sim.cmdStreamResume(3, 41, 1, 10)
    case.wait(lambda: case.echo(slow) and case.closed(slow), 120, "Paused connection did not recover")
    case.verify(slow)
    case.verify(fast)
    case.overlap()
    case.check(any(e[4] == "WRITE" and e[5] > e[6] > 0 for e in case.events()),
               "No positive partial write observed")
    case.finish()
