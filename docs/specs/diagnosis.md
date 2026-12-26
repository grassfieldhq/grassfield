# "Why is it slow?"

The diagnosis of ADR-0094 D-11 (slice 3.1, built): `shell/search/Why.js`, `Why.qml`, `why-measure.sh`.

The command **Why Is It Slow?** measures this computer for `search.whyMeasureMs` and says what slows it down, in Search's detail view
(`docs/specs/command-palette.md` section 3.7). **It has no model and no network, and it changes nothing.** One word finds it like any command ("slow", "lag"); a sentence of two
to fourteen words that holds a word of slowness, in English or French ("why is my computer so slow?", « pourquoi ça rame ? »), puts it
first (`Why.asks`). Return keeps Search open: the horizon line, then the findings, then every measure, so that "nothing was found" can
be checked too.

`why-measure.sh` reads `/proc` and `/sys` twice, the free space, and the person's own crashes of the last hour (`coredumpctl`). `Why.js`
decides, purely; `Why.qml` words it. Each finding gives its measure and its limit:

| Finding | Measure | Limit |
|---|---|---|
| An app does not respond | the mark of ADR-0035 (`NotResponding`) | any |
| Memory | share of the last 10 s in which a program waited for memory (`/proc/pressure/memory`) | 10% |
| Memory, where the kernel gives no pressure | memory left | below 5% |
| Processor | busy during the measure, all cores | 85% |
| Heat | the processor counted a slow-down during the measure (Intel's counters; silent elsewhere) | any |
| Disk | share of the last 10 s in which a program waited for the disk (`/proc/pressure/io`) | 20% |
| Free space, `/` and the home folder | free | below 5% and below 10 GiB |
| One program on one core | that core, when the whole processor is not busy | 90% |
| Low Power Mode | on | |
| Internet | not reached | |
| Wi-Fi | signal | below 35% |
| Crashes | in the last hour, the three programs that closed the most | 1 |

- **The program that takes the most is named**, once for all its processes: the app of the window they come from; the command itself when
  it was started in a terminal; "The system" for the kernel's threads. Memory adds what processes share, so it is "about".
- **What cannot be read is not guessed**: another user's bytes on the disk, a counter the machine does not have, a script cut before its
  end ("This computer could not be measured").
- **Buttons**: the app or page of the first finding that has one (Activity, Storage, Battery or Energy, Network, Wi-Fi), Measure Again, Copy.
- Closing the view, a new query or closing Search stops the measure. Nothing runs at rest and nothing is kept.
- The limits are estimates, to be checked on real machines; a finding says its limit so that a person can judge it.
- **Tests:** `tests/unit/tst_searchwhy.qml` (each limit, at it and just under it), `tests/shell/search_why.sh` (the real Search and script
  over a machine made of files).
