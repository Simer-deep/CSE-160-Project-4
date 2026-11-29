from stream_common import StreamCase


def run():
    first = (1, 10, 3, 41, 7)
    second = (4, 10, 3, 41, 8)
    case = StreamCase([first, second])
    sim = case.sim
    case.prepare(keepOpen=(first, second))
    case.start()
    case.wait(lambda: case.echo(first) and case.echo(second), 120, "Initial echoes failed")
    case.verify(first)
    case.verify(second)
    case.overlap()
    sim.cmdStreamClose(4, 10)
    case.wait(lambda: case.closed(second), 90, "Second connection did not close")
    case.check(not case.closed(first), "Closing one socket closed the other")
    sim.cmdStreamNext(1, 10, 9, True)
    case.wait(lambda: case.echo(first, 32, 9), 45, "Second message failed after peer closed")
    case.verify(first, 32, 9)
    replacement = (4, 10, 3, 41, 10)
    sim.cmdStreamClient(4, 10, 3, 41, 10)
    case.wait(lambda: bool(case.matches(replacement, "ESTABLISHED", tag=10)) and
              len(case.matches(replacement, "ACCEPT", True)) == 2,
              45, "Listener did not accept a replacement connection")
    sim.cmdStreamStart(4, 10)
    case.wait(lambda: case.echo(replacement), 90, "Replacement echo failed")
    case.verify(replacement)
    events = case.events()
    accepted = case.matches(replacement, "ACCEPT", True)[-1]
    case.check(any(e[3] == case.pair(replacement, True) and e[4] == "LINE" and e[6] == 256
                   for e in events[events.index(accepted) + 1:]), "Replacement message did not reach server")
    sim.cmdStreamClose(1, 10)
    case.wait(lambda: case.closed(first, tag=9) and case.closed(replacement, tag=10) and
              len(case.matches(replacement, "CLOSE_OK", True)) == 2,
              90, "Final closes did not complete")
    case.finish()
