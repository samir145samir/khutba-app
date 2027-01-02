# Scrolling in Safari

Times in ms. 'plain' is a page with only text: what this machine can do at best.

| run | fps moving | median | p95 | longest | >34 | >50 | >34 per s | page code median/longest | screen pictures per s / longest |
|---|---|---|---|---|---|---|---|---|---|
| current-day | 48.1 | 17 | 43 | 420 | 283 | 156 | 3.37 | 0/36 | 61.6 / 250 |
| current-night | 49.1 | 17 | 38 | 457 | 237 | 134 | 2.87 | 0/64 | 61.7 / 1083 |
| current-plain | 47.1 | 17 | 33 | 4177 | 116 | 62 | 2.16 | 0/0 | 43.9 / 1188 |
| small-day | 56.5 | 17 | 22 | 320 | 115 | 57 | 1.16 | 0/18 | 76.6 / 128 |
| small-night | 36.2 | 17 | 31 | 15009 | 167 | 88 | 1.44 | 0/110 | 69.6 / 902 |
| small-plain | 58.1 | 17 | 21 | 394 | 51 | 19 | 0.8 | 0/0 | 74.3 / 483 |

## current-day

402 x 654, page 11352 px high, opened 2 time(s)

| part (while moving) | seconds | fps | p95 | longest | >34 | >50 |
|---|---|---|---|---|---|---|
| Die Freitagspredigt live in de | 17.8 | 33.1 | 91 | 420 | 134 | 74 |
| Mehr braucht es nicht. | 10.5 | 54.2 | 29 | 107 | 23 | 12 |
| Jetzt schon ausprobieren. | 11.8 | 57.2 | 23 | 154 | 9 | 6 |
| Warum wir deinen Standort brau | 10.7 | 35.3 | 78 | 283 | 71 | 40 |
| 27 Sprachen. Jeder liest in se | 1.0 | 52.1 | 43 | 59 | 5 | 1 |
| Eine KI übersetzt, und sie mac | 3.3 | 57.9 | 22 | 47 | 4 | 0 |
| Unser Ziel: alles auf deinem H | 9.2 | 54.9 | 22 | 414 | 10 | 6 |
| Unser Versprechen | 5.8 | 59.2 | 21 | 33 | 0 | 0 |
| Für Moscheen: ein Handy und ei | 5.8 | 52.1 | 33 | 204 | 12 | 7 |
| Was du brauchst | 4.3 | 53.8 | 31 | 93 | 9 | 5 |
| Wer macht das? | 3.9 | 52.7 | 33 | 113 | 6 | 5 |

Swipes: 34, with a problem: 3
- down-slow at 0: the page did not follow
- flicks-turn at 1221: jumped back [[1798890513457, 1460, 1143]]
- flicks-turn at 6594: jumped back [[1798890526040, 6833, 6793], [1798890526095, 6793, 6634], [1798890526136, 6634, 6515], [1798890526730, 6635, 5738], [1798890526766, 5738, 5483]]

The bars of Safari changed the height of the window 44 times (572 to 754)

Events:
- 2 x changed: canvas#tree size: 300x150 -> 1005x1323
- 1 x changed: canvas#tree opacity: 0 -> 0.9
- 1 x changed: canvas#tree opacity: 0.9 -> 1
- 1 x changed: canvas#tree opacity: 0 -> 0.7
- 1 x changed: canvas#tree opacity: 0.7 -> 1
- 1 x changed: canvas#tree opacity: 1 -> 0

## current-night

402 x 714, page 11310 px high, opened 1 time(s)

| part (while moving) | seconds | fps | p95 | longest | >34 | >50 |
|---|---|---|---|---|---|---|
| Die Freitagspredigt live in de | 21.3 | 35.7 | 88 | 457 | 129 | 80 |
| Mehr braucht es nicht. | 10.1 | 54.4 | 30 | 128 | 23 | 13 |
| Jetzt schon ausprobieren. | 10.9 | 56.7 | 23 | 124 | 10 | 6 |
| Warum wir deinen Standort brau | 13.3 | 42.4 | 45 | 373 | 53 | 23 |
| 27 Sprachen. Jeder liest in se | 2.8 | 54.9 | 23 | 93 | 5 | 3 |
| Eine KI übersetzt, und sie mac | 3.2 | 55.3 | 22 | 114 | 4 | 3 |
| Unser Ziel: alles auf deinem H | 6.0 | 59.5 | 22 | 46 | 2 | 0 |
| Unser Versprechen | 5.3 | 58.8 | 21 | 77 | 3 | 1 |
| Für Moscheen: ein Handy und ei | 4.0 | 59.5 | 21 | 38 | 1 | 0 |
| Was du brauchst | 2.2 | 57.9 | 23 | 92 | 1 | 1 |
| Wer macht das? | 1.8 | 51.4 | 35 | 100 | 5 | 4 |
| Beta laden HilfeDatenschutzBed | 1.8 | 60.0 | 21 | 36 | 1 | 0 |

Swipes: 35, with a problem: 1
- flicks-turn at 4325: jumped back [[1798891092361, 4404, 4205], [1798891092734, 4205, 2129], [1798891092808, 2129, 1899], [1798891092871, 1899, 1817], [1798891092900, 1817, 1778]]

The bars of Safari changed the height of the window 29 times (704 to 754)

Events:
- 1 x changed: canvas#tree size: 300x150 -> 1005x1323
- 1 x changed: canvas#tree opacity: 0 -> 0.9
- 1 x changed: canvas#tree opacity: 0.9 -> 1

## current-plain

402 x 714, page 8995 px high, opened 1 time(s)

| part (while moving) | seconds | fps | p95 | longest | >34 | >50 |
|---|---|---|---|---|---|---|
| Part 1 | 11.7 | 24.1 | 56 | 4177 | 26 | 18 |
| Part 2 | 10.2 | 47.8 | 49 | 323 | 40 | 24 |
| Part 3 | 1.1 | 57.7 | 24 | 51 | 2 | 1 |
| Part 4 | 1.1 | 59.4 | 25 | 39 | 1 | 0 |
| Part 5 | 5.3 | 59.6 | 21 | 51 | 1 | 1 |
| Part 6 | 6.1 | 50.0 | 38 | 314 | 17 | 9 |
| Part 7 | 5.1 | 59.4 | 24 | 43 | 3 | 0 |
| Part 8 | 0.9 | 52.5 | 36 | 59 | 4 | 1 |
| Part 9 | 1.5 | 54.0 | 31 | 95 | 3 | 2 |
| Part 10 | 5.8 | 55.0 | 27 | 154 | 11 | 5 |
| Part 11 | 4.9 | 53.3 | 24 | 454 | 8 | 1 |

Swipes: 29, with a problem: 6
- down-normal at 7821: jumped back [[1798890165114, 8094, 8090], [1798890165132, 8090, 8084], [1798890165147, 8084, 8079], [1798890165167, 8079, 8073], [1798890165184, 8073, 8067]]
- flicks-down at 0: the page did not follow
- flicks-up at 119: the page did not follow
- flicks-turn at 0: the page did not follow
- flicks-turn at 0: the page did not follow
- flicks-turn at 0: the page did not follow

The bars of Safari changed the height of the window 16 times (459 to 754)

Events:

## small-day

375 x 549, page 11206 px high, opened 1 time(s)

| part (while moving) | seconds | fps | p95 | longest | >34 | >50 |
|---|---|---|---|---|---|---|
| Die Freitagspredigt live in de | 30.0 | 52.7 | 32 | 320 | 65 | 33 |
| Mehr braucht es nicht. | 7.9 | 57.9 | 21 | 127 | 7 | 2 |
| Jetzt schon ausprobieren. | 11.0 | 58.9 | 20 | 72 | 5 | 3 |
| Warum wir deinen Standort brau | 16.4 | 56.4 | 21 | 138 | 22 | 11 |
| 27 Sprachen. Jeder liest in se | 2.8 | 58.7 | 18 | 48 | 2 | 0 |
| Eine KI übersetzt, und sie mac | 1.5 | 57.3 | 22 | 41 | 3 | 0 |
| Unser Ziel: alles auf deinem H | 6.7 | 59.4 | 18 | 33 | 0 | 0 |
| Unser Versprechen | 5.0 | 59.5 | 18 | 66 | 1 | 1 |
| Für Moscheen: ein Handy und ei | 6.9 | 57.8 | 18 | 87 | 5 | 3 |
| Was du brauchst | 5.6 | 58.3 | 18 | 93 | 3 | 2 |
| Wer macht das? | 4.3 | 60.0 | 18 | 53 | 1 | 1 |
| Beta laden HilfeDatenschutzBed | 1.1 | 55.5 | 33 | 51 | 1 | 1 |

Swipes: 37, with a problem: 2
- flicks-turn at 346: jumped back [[1798890398376, 528, 467], [1798890398449, 467, 346], [1798890398476, 346, 315], [1798890398493, 315, 285]]
- flicks-turn at 4671: jumped back [[1798890411847, 4792, 4731], [1798890411895, 4731, 4640], [1798890411930, 4640, 4579], [1798890411974, 4579, 4549], [1798890412051, 4640, 4549]]

The bars of Safari changed the height of the window 30 times (549 to 589)

Events:
- 1 x changed: canvas#tree size: 300x150 -> 750x830
- 1 x changed: canvas#tree opacity: 0 -> 0.9
- 1 x changed: canvas#tree opacity: 0.9 -> 1
- 1 x changed: canvas#tree opacity: 1 -> 0
- 1 x changed: canvas#tree opacity: 0 -> 0.7
- 1 x changed: canvas#tree opacity: 0.7 -> 1

## small-night

375 x 549, page 11206 px high, opened 1 time(s)

| part (while moving) | seconds | fps | p95 | longest | >34 | >50 |
|---|---|---|---|---|---|---|
| Die Freitagspredigt live in de | 29.1 | 46.0 | 36 | 554 | 72 | 38 |
| Mehr braucht es nicht. | 7.9 | 53.2 | 28 | 268 | 13 | 9 |
| Jetzt schon ausprobieren. | 10.6 | 56.7 | 21 | 102 | 12 | 6 |
| Warum wir deinen Standort brau | 6.9 | 42.1 | 50 | 649 | 31 | 14 |
| 27 Sprachen. Jeder liest in se | 2.7 | 54.8 | 20 | 118 | 4 | 4 |
| Eine KI übersetzt, und sie mac | 4.4 | 55.6 | 19 | 160 | 4 | 3 |
| Unser Ziel: alles auf deinem H | 6.5 | 53.3 | 20 | 405 | 7 | 5 |
| Unser Versprechen | 3.0 | 59.7 | 21 | 48 | 1 | 0 |
| Für Moscheen: ein Handy und ei | 35.6 | 3.5 | 32 | 15009 | 6 | 4 |
| Was du brauchst | 3.3 | 57.8 | 31 | 49 | 5 | 0 |
| Wer macht das? | 5.2 | 53.4 | 33 | 212 | 11 | 4 |
| Beta laden HilfeDatenschutzBed | 1.1 | 50.7 | 20 | 190 | 1 | 1 |

Swipes: 34, with a problem: 1
- flicks-turn at 6661: jumped back [[1798890805657, 6844, 6814], [1798890805677, 6814, 6783], [1798890805734, 6783, 6753], [1798890805746, 6753, 6631], [1798890805779, 6631, 6601]]

The bars of Safari changed the height of the window 24 times (549 to 589)

Events:
- 1 x changed: canvas#tree size: 300x150 -> 750x830
- 1 x changed: canvas#tree opacity: 0 -> 0.6
- 1 x changed: canvas#tree opacity: 0.6 -> 1

## small-plain

375 x 549, page 8876 px high, opened 2 time(s)

| part (while moving) | seconds | fps | p95 | longest | >34 | >50 |
|---|---|---|---|---|---|---|
| Part 1 | 9.8 | 57.6 | 20 | 94 | 13 | 2 |
| Part 2 | 11.9 | 59.1 | 21 | 75 | 7 | 4 |
| Part 3 | 4.4 | 59.5 | 20 | 52 | 3 | 1 |
| Part 4 | 3.2 | 59.2 | 20 | 52 | 1 | 1 |
| Part 5 | 5.5 | 58.1 | 22 | 89 | 6 | 3 |
| Part 6 | 7.5 | 53.7 | 24 | 394 | 10 | 5 |
| Part 7 | 4.5 | 58.2 | 20 | 56 | 4 | 2 |
| Part 8 | 3.7 | 60.0 | 19 | 25 | 0 | 0 |
| Part 9 | 3.3 | 60.3 | 19 | 31 | 0 | 0 |
| Part 10 | 5.4 | 58.8 | 23 | 49 | 3 | 0 |
| Part 11 | 4.9 | 57.5 | 26 | 85 | 4 | 1 |

Swipes: 29, with a problem: 2
- down-fast at 8114: the page did not follow
- flicks-turn at 4083: jumped back [[1798890169616, 4265, 4204], [1798890169669, 4204, 4083], [1798890170233, 4104, 3949], [1798890170241, 3949, 3860], [1798890170265, 3860, 3832]]

The bars of Safari changed the height of the window 16 times (549 to 589)

Events:
