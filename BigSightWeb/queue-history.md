# Comiket queue estimates

The [admission model](admission.mjs) uses separate summer and winter observations. C109 uses winter by default. The summer option compares queue behavior on the same C109 floor plan and schedule. The reports come from different years, layouts, attendance levels and ticket arrangements. They cannot isolate the effect of temperature.

## Admission inputs

All times are local. Each pair below gives approximate arrival at the queue or reception and entry. Station-only arrivals were excluded. A few sources give venue arrival, line formation, or arrival at a hall door as a proxy. Times described as just after an hour are represented by five minutes past. Rows from roundups may overlap individual accounts. The counts in the viewer refer to calibration points, not independent attendees.

| Season and route | Time pairs and sources |
|---|---|
| Winter early East | [C105 07:20 → 10:30](https://note.com/iwa18_gunz/n/n411612792f2a), [C107 08:50 → 10:40 at East 6](https://akihabara-bc.jp/comiket-beginner-guide/) |
| Winter early West/South | [C107 07:33 → 10:40](https://note.com/riria0_03/n/n81c65a4bf829), [C107 08:30 at venue → 10:30](https://note.com/lucky_tern173/n/n4d0d68aeb564) |
| Winter morning East | [C107 07:30 → 11:30 and 08:14 → 11:34](https://note.com/ult_bomb_tanaka/n/n58af674c77ac), [08:00 → 11:38](https://note.com/mono2310/n/n93db03c062a9), [09:05 → 11:50](https://note.com/jinve/n/ned785ea2490b) |
| Winter morning West/South | [C107 08:10 → 11:20](https://note.com/daifu_takehito/n/n472e5bc0eaee), [10:00 at venue → 11:40 via shared approach](https://note.com/culmaru_toybox/n/n92aac1e1ca6a) |
| Winter afternoon | [C107 day one roundup](https://ranking.zonosite.com/2025/12/30/post-14813/) gives 09:00 → 12:30, 10:05 → 13:00, 11:30 and noon → 13:05, 12:30 → 13:30 and 13:00 → 14:00. [Two C107 reports](https://akihabara-bc.jp/comiket-beginner-guide/) add 12:13 → 13:40 and 12:20 → 13:20. |
| Summer early | [C106 East 09:30 → by 10:40](https://note.com/soumaniaks/n/nad01293e602b), [C108 West/South 07:45–08:00 midpoint → 10:36](https://akihabara-bc.jp/comiket-beginner-guide/) |
| Summer morning | [C106 East 08:50 → 11:41](https://blog.livedoor.jp/reer121/archives/59360816.html), [C106 West/South 11:00 → 12:00](https://ameblo.jp/ni-sakura/entry-12923728608.html) |
| Summer afternoon | [C108 09:10 → 12:30](https://akihabara-bc.jp/comiket-beginner-guide/), [10:20 → 12:30](https://note.com/cado8518/n/nf26df5d0c189), [11:07 → 12:35 and 11:45 → 12:45](https://lumiblog.fc2.net/blog-entry-73.html), [C106 11:20 → 12:40](https://note.com/genial_rat5620/n/n5f564a2b8a8d) |

## Attendance and gate variation

The reported totals include participants across the entire event day. Public gate headcounts and ticket splits are unknown. The daily totals serve as a proxy for crowd pressure.

| Event | Day 1 | Day 2 |
|---|---:|---:|
| [C105](https://www2.comiket.co.jp/info-a/C105/C105AfterReport.html) | 150,000 | 150,000 |
| [C106](https://comiket.co.jp/info-a/C106/C106AfterReport.html) | 130,000 | 120,000 |
| [C107](https://comiket.co.jp/info-a/C107/C107AfterReport.html) | 150,000 | 150,000 |
| [C108](https://www.comiket.co.jp/info-a/C108/C108AfterReport.html) | 130,000 | 130,000 |

The season defaults use C107 and C108 as scenarios. C109 daily totals are unknown. Historical delays after opening are normalized to the season baseline using the ratio of baseline to observed daily attendance. At runtime the fitted delay scales by selected daily attendance divided by baseline, times gate crowd. Recorded movement durations use the same scaling. Time spent waiting for scheduled opening stays fixed. The default gate multiplier is a triangular draw from 85% to 115% with a peak at 100%. The preview holds the draw through entry and table visits. Restart or exit to resample, or select a fixed multiplier. The linear response and spread are simulation choices, not measured gate capacities.

## Model limits

Within each season, ticket and route, isotonic regression pools adjacent reversals in entry times. The model interpolates linearly between fitted points. It never admits someone before scheduled opening or less than three minutes after joining. When reports start late, the model adds an opening-time entry anchor 150 minutes before early or afternoon opening, or 270 minutes before morning opening. If reports end before opening, each additional minute of arrival delay adds 0.08, 0.24 or 0.40 minutes to early, morning or afternoon entry until opening. The East projection is capped at noon for the change of route, subject to the three-minute minimum. After the last anchor, the three-minute minimum eventually takes over. These extrapolation rules are assumptions. In particular, each summer early and morning route has only one observation.

Movement uses the reported interval from the start of line movement to entry where available. East early uses 25 minutes in winter (first row moving) and 15 in summer. East morning uses 30, 24 and 20 minutes in winter and 16 in summer. Winter West/South morning uses 30 minutes. Elsewhere movement starts at opening or when the visitor arrives, whichever is later. The three-minute minimum can move the animation start earlier. The hold and release waves are illustrative, including their size and cadence.

## Circle waits

The CiRCLES simulator catalogue contains space assignments and Web Catalog IDs but no aggregate interest counts. Personal favorite lists are excluded. The optional local CSV accepts a header `wcid,count` and unique C109 IDs paired with nonnegative integer counts. The file is read in browser memory. A missing row draws a fixed popularity for that ID from a heavy-tailed distribution. The median is about 9 people at peak for a wall space, 2 at a row end and under 1 mid-row. Caps are 400, 40 and 25. About 6% of wall spaces exceed 100, in line with the headcounts implied by the 50 and 130 minute reports below at 35 seconds per sale (roughly 85 and 220). The distribution is a simulation choice and says nothing about a real circle. An explicit zero represents no visitors ahead. With counts, the model assumes 2.5% of interest marks are in line at peak, capped at 400 people before scaling. That conversion is uncalibrated.

Wall lines build from 10:30, peak from 11:15 to 12:30 and shrink through the afternoon. Row lines build later, from about 11:00 to noon. This follows [a C107 seller](https://note.com/keirono/n/n11bf93fe937c) who saw early entrants queue at the walls first while ordinary rows stayed quiet for half an hour. Each space also has a fixed closing time. In the model 70% of spaces with a peak line of 25 or more sell out between 11:40 and 14:20, and 35% of the rest between 12:15 and 15:50. Reports include sell-outs at [12:30](https://note.com/morghenrate/n/n1b66dbe65b95), [about 14:00](https://note.com/nomizone/n/n1472786a14ab) and [15:00](https://note.com/minus131/n/n6bea7af36686). About a fifth of sellers have packed up by 15:00 and under half by 15:30. The shares are assumptions. Crowd pressure and a deterministic per-ID time fluctuation also adjust the queue length. The service rate of 22–55 seconds per transaction is simulated per ID. Screen space and obstacles limit how much of the line is displayed.

[A C107 wall-circle report](https://note.com/daifu_takehito/n/n472e5bc0eaee) describes a 50-minute wait ending at 12:20. [A C108 South report](https://note.com/zinc_08150816/n/n852fc6447463) describes joining around 13:40 and checking the time at 15:50 after the interaction. The 130-minute example includes that interaction and is approximate. The examples replay durations only. Their headcounts are inferred, and the rendered line may be shorter because of space constraints.

## Hall crowd estimates

The [Comic Market Committee’s C108 report](https://www.comiket.co.jp/info-a/C108/C108AfterReport.html) gives 130,000 participants on each day. These are manual estimates from its elevated photographs. The report does not identify the individual photographers or give the exposure times. The photos show summer conditions. Using them for C109 winter is an extrapolation.

| C108 source | Sample area in original pixels (left, top, width, height) | Approx. visitors | Approx. facing tables |
|---|---|---:|---:|
| [East 2](https://www.comiket.co.jp/info-a/C108/images/C108-3-1.jpeg) | 1370, 2172, 1160, 900 · left aisle below cross aisle | 14 | 10 |
| Same view | right aisle over the same depth | 27 | 10 |
| [East 7](https://www.comiket.co.jp/info-a/C108/images/C108-3-2.jpeg) | 370, 2250, 990, 780 · diagonal aisle between displays | 12 | 6 |
| [South 2](https://www.comiket.co.jp/info-a/C108/images/C108-3-3.jpeg) | 2000, 2312, 1200, 760 · foreground from blue shirt through pair in white to reader at right | 7 | 5 |

Count visible visitors on the public side, including browsers and people in line. Exclude exhibitors behind displays and people in adjoining cross aisles. Estimate full 1.8 m table equivalents along both edges from booth divisions and chairs. Perspective, hidden heads and ambiguous booth boundaries make these rough local samples. They cannot establish hall-wide attendance or distinguish queue members from passersby.

[Hall density](hall-density.mjs) divides summed visitors by summed table equivalents. East 1–3 uses East 2, South 1–2 uses South 2, and West 1–2 uses the pooled 60/31 fallback. For busy periods the model uses the busier East 2 row (27 per ten tables) instead of the two-row average (20.5). It applies the same 27/20.5 factor to the other halls as an assumption. Daily attendance scales the result relative to 130,000. Occupancy through the day is 18% at 11:00, 45% at 11:30, 90% at noon and full from 12:15 to 13:30 with a slight dip before afternoon entry. It falls to 80% at 14:00, 60% at 14:30 and 38% at 15:00. The shape follows the C107 seller above, who found the aisles sparse until 11:30, lively after noon, calmer near 14:00 and packing up in earnest after 14:30. [Another C107 seller](https://note.com/morghenrate/n/n1b66dbe65b95) put the peak one to two hours after opening with sales trailing on later than before. These are two people's impressions, not counts. Spatial variation, walking speeds and time curves are illustrative. The gate surge setting describes gate congestion only. The viewer shows a busy-period row target per ten tables adjusted for time and attendance, before local variation. Visible queue slots consume part of that target. Furniture, walls and personal spacing can reduce the number drawn. The photos do not change service times, circle popularity or gate estimates.

The wider [East 2 view](https://www.comiket.co.jp/info-a/C108/images/C108-3-1.jpeg) shows a continuous band of people across the row ends (crop 1370, 1930, 1160, 620). The row samples above exclude this traffic. The simulation locates cross aisles using gaps of 3.5–24 m along catalogue rows. Within those gaps visitors move perpendicular to the table aisles. The Photo baseline uses a jittered 0.68 m grid and 0.60 m minimum spacing for passersby. The photograph provides no precise ground-plane scale. The 68 m drawing radius is a rendering limit.

**Packed** is the default hall scenario. It multiplies the row target by 1.55, reduces the cross-aisle grid spacing to 0.57 m and allows visitor centres as close as 0.49 m. These settings simulate a squeeze and are independent of the photo counts. They leave the gate and circle wait estimates unchanged.

In Walk mode each visitor or reserved queue position within 1.6 m contributes a weight that falls linearly from one to zero. Once the sum reaches 0.5, the walking speed cap is 1.65 m/s divided by one plus 0.31 times the sum, with a 0.35 m/s floor. Sprint uses the same cap in a crowd. Nearby people make room at the camera so the player can pass through a bottleneck. This is a visual approximation, not a pedestrian safety model.

**Outer aisles** use the venue’s ground-floor polygons for East 1–3, East 7, West 1–2 and South 1–2. Open floor more than 2.45 m from table centres gets a separate stream of pedestrians moving parallel to nearby hall edges. The model excludes mapped rooms and obstacles. This traffic shares the attendance and time curves and counts toward walking resistance. The grid spacing (0.69 m packed, 0.83 m baseline) and occupancy are simulated. This covers the indoor perimeter only.

## Outdoor wall-circle lines

For a wall space with 18 or more people ahead, the viewer keeps up to six at the table and searches along the hall edge for a clear opening facing away from the table. It checks the venue collision model, floor height and existing lines. Outside, a separate waiting group forms up to four abreast and advances as the indoor part moves up. The indoor sign reads 列途中 and the outdoor tail shows the space and 最後尾. People walk in through the opening when the indoor part moves up, and new arrivals walk out through it to the tail. If no opening fits, the viewer keeps the indoor line. Space constraints can shorten the visible group without changing the estimated wait.

The split threshold, rows and locations are illustrative. The [committee’s C108 outdoor photograph](https://www.comiket.co.jp/info-a/C108/images/C108-2-1.jpeg) is a visual reference for spacing. It does not establish a particular circle’s location or demand. For a demonstration choose East 1–3, ア42a, the 50-minute example, and Visit table. Reopen C109 and choose View outdoor tail. This applies the example to the selected space, without implying this was its historical queue.

## Independent visitors

A persistent group of 480 shoppers at 130,000 daily participants scales with the attendance setting and the time of day. Other figures supply background crowd density, sellers and estimated lines. Each shopper samples catalogue spaces, scores the trip using distance, local interest data or placement, the estimated wait, other shoppers and a personal preference for changing halls. A weighted A* search uses a one-metre grid with intermediate clearance checks against furniture, venue solids and the ground floor. Route work is spread across frames. Unreachable choices are retried. Before 15:25, each destination selection has a 7% chance of seeking a circle on the opposite side of the venue. This is a simulation setting. Ground-floor paths on either side connect to a fixed route via the East Galleria, Connecting Bridge, North Concourse, Entrance Hall and West Atrium. Visitors interpolate height on the escalators. The route maintains the 5.6 m deck height across a roughly half-metre seam in the floor data at North Concourse. Bridge trips count when shoppers reach the destination queue.

At arrival each circle ID has a first-in, first-out line. The initial number ahead comes from the demand estimate. The shopper waits through the service intervals, approaches the table, then selects a new destination. Long waits are represented near the table with a limited number of visible positions. Outdoor line animations remain separate. The visitor model does not modify the admission or user-facing wait estimator. Routes advance in real time while the simulation runs. Queue service follows the event clock. The two agree at 1× speed.

Season changes clothing thickness. Each hand may carry a separate shopping bag, including wide bags, alongside an optional backpack. Nobody carries purchases on the way in. Bags appear in the halls from 10:45 and reach their full share by 13:00, and a tracked shopper gains them with each completed visit. Visitor clearance depends on the direction of approach and the projected size of the load. The model slows or sidesteps people in tight spaces and permits squeezing after a pause. It approximates clearance rather than simulating rigid-body collisions. Clothing, bag frequencies and trip preferences are illustrative.

## Aisle traffic

Background visitors walk beyond their starting tables. They try diagonal passing steps, yield in tight spaces and turn when blocked. Some walk in pairs, adjust pace to stay together, or face a nearby table for a short browsing stop. The simulation updates people starting within 22 m on every crowd tick. Five staggered groups share the work for more distant people. This local traffic repopulates when the nearby scene rebuilds. Only the independent visitor group retains destinations and queue positions across rebuilds. Sellers stay seated and people waiting in line move at the service cadence.

## Concourse traffic

[Concourse walkers](concourse.mjs) follow fixed routes over the Entrance Plaza, Connecting Bridge, East Galleria and Atrium, using the escalators and stairs in the venue model. They keep left, queue at narrow points and stand on escalators. Everyone who passes a wristband check walks on from there to the halls. Visitors who arrive after the afternoon line has cleared at about 14:00 come in over Yagura Bridge without waiting. People leaving use the Entrance Hall doors south of the tower and the outer lane of the bridge. Traffic between halls peaks around 13:00 and the walk home around 15:00 to 16:00. Rates are 0.3 to 0.5 people per second per route at 130,000 participants, chosen to keep the escalators moving. They are below real throughput, which has not been measured here. People leaving a hall by a connected doorway join this traffic, and arrivals take the place of the next visitor due through the same door.

## Exhibit floors, outdoor areas and access roads

The [corporate pamphlet, pages 10–13](https://www.comiket.co.jp/info-a/C109/C109kigyou/C109_Kigyou_Booth_Pamphlet.pdf#page=10) gives the block outlines and numbers for 105 standard and 22 mini booths. The model fits them to the 15 m floor of West 3–4 and South 3–4. The [catalogue notes](https://www.comiket.co.jp/info-a/C109/C109CtlgNotes.pdf) and [food guide](https://www.comiket.co.jp/info-a/C109/C109Food.html) inform the outdoor service locations, cosplay areas and operating times. The East parking vans and the afternoon East 7 vans appear at different times. Their trip between locations is omitted. The 33 photo groups represent activity within the areas. Positions can move a few metres to keep the walking lanes free.

[Grounds](grounds.mjs) builds local queues in 0.81 m steps. It checks each place against the floor, fixtures, other queues and walking lanes. Where the front customer has room to leave, a transaction takes 17–30 seconds at an exhibit or 29–42 seconds at a food van. The queue advances one place and the departing customer keeps their appearance. Clothing, bag loads, wristband colours, photo group sizes and service rates are modelling choices. These queues do not use the circle popularity model.

The [path data](../BigSightEvent/Sources/BigSightEvent/Resources/routes.json) adds 33 routes in 60 directions, with rates for station arrivals, departures, lunch, exhibits, photography and local walking. Departures grow towards closing. Short pulses approximate groups arriving from a train. The model does not track the same individual from a station to a waiting column or reproduce a timetable.

[Road traffic](road-traffic.mjs) follows five lanes derived from the road centrelines. Vehicles slow behind one another. The East crossing has a 64-second cycle with 20 seconds for cars, a clearance interval, 11 seconds for pedestrians to start crossing and time for those already on the crossing to finish. The signal holds traffic for walkers and the player. Vehicle counts, speeds and timing are illustrative.

The lighting uses the National Astronomical Observatory of Japan’s Tokyo tables for [December](https://eco.mtk.nao.ac.jp/koyomi/dni/2026/s1312.html) and [August](https://eco.mtk.nao.ac.jp/koyomi/dni/2026/s1308.html). Winter sunrise is 06:50 and sunset is 16:36 on day 1 and 16:37 thereafter. Summer uses August 15 as a reference. The sky, water, sun intensity and colour change around those times. The direction of baked shadows stays fixed.

## Waiting areas

No published headcount was found for any of these lines. Both morning sizes are estimates from the area the line covers. The committee says the number of morning wristbands is [limited by the area of the waiting line](https://comiket.co.jp/info-a/C106/C106AfterReport.html), so both areas are assumed to be nearly full. Line sizes scale with attendance. All lines share one [movement model](waiting-line.mjs).

### East

The [East lot](lot.mjs) holds 56 columns, eight abreast and 41 to 97 rows deep, about 36,000 people at the peak or 24% of a 150,000 day. They run from beside East 7 to the south end of East 8, with about 25 m left clear on the hall side and 20 m along the seawall.

- The [C105 map](https://www.comiket.co.jp/info-a/TAFO/C105TAFO/C105_InternationalMap.pdf) shades the full width of the lot from the north end of East 7 to the south end of East 8.
- A [numbering memo](https://nix-in-desertis.blog.jp/archives/52145903.html) counts a zone and a column, with eight columns in a zone. Zones 1 to 4 fill the paved lot and later ones the gravel lot beyond. Here seven zones share one paved area.
- The [committee's C106 photo](https://comiket.co.jp/info-a/C106/images/C106-1-1.jpeg) shows people sitting on the asphalt in blocks marked by cones and striped bars. The [C107 rooftop photo](https://comiket.co.jp/info-a/C107/images/C107-1-2.jpeg) shows the same in winter with mostly black coats.
- Early entrants drew the route in [C106](https://bshigurashi.jugem.jp/?eid=277) and [C107](https://bshigurashi.jugem.jp/?eid=294). Columns face the sea and leave along the seawall, go round the south end of East 8 and come up the road between the old halls and East 7/8. There the line divides between the old halls and East 7/8.
- People may leave the line and return by a set time. The rows then stand, close up and wait again. Whole columns leave one after another behind staff, with stops on the way for the group ahead and the wristband check.

After the check, six files enter East 3 through its side shutters and spread over East 1 to 3. Two carry on through the Link Space to East 7. The C106 and C107 authors entered East 6 instead, so the C109 doors are an assumption.

| Report | Moves, enters | Model |
|---|---|---|
| [C106 early 1の3](https://bshigurashi.jugem.jp/?eid=277) | in at 10:30 | 10:06, 10:32 |
| [C107 early 1の5, formed 08:38](https://bshigurashi.jugem.jp/?eid=294) | 10:28, by 10:40 | 10:27, 10:33 |
| [C107 morning, 07:30](https://note.com/ult_bomb_tanaka/n/n58af674c77ac) | just after 11:00, 11:30 | 11:24, 11:32 |
| [C107 morning, 08:00](https://note.com/mono2310/n/n93db03c062a9) | 11:08, 11:38 | 11:31, 11:39 |
| [C107 morning 7の2, 09:05](https://note.com/jinve/n/ned785ea2490b) | 11:30, 11:50 | 11:45, 11:55 |

Morning columns in the model start walking 15 to 25 minutes later than reported. The lot is empty at about 12:12.

### Morning West and South

The [promenade line](promenade.mjs) holds fourteen blocks, eight abreast, about 13,200 people on a 150,000 day. Nine stand on the plaza in front of Yagura Bridge, three along the Center Promenade and two on Tsudoi Bridge. Nobody waits on the roads that cross it.

The plaza follows [fixed-camera footage of C108](https://www.youtube.com/watch?v=hRiiuyruPvs) filmed from the Ariake Washington Hotel by [ComicMarketRecord](https://www.youtube.com/@ComicMarketRecord). The camera position was solved from surrounding buildings, which puts it about 44 m up on the north side of the hotel, and the edges of the crowd were then read off as ground positions. Expect errors of a few metres. The plaza trees in the model are slightly further apart than the real ones, so blocks are placed relative to the trees.

| C108 footage | Real plaza | Model at 130,000 |
|---|---|---|
| 07:47 | west and canopy sides full, centre kept clear | the same, about 3,100 people |
| 08:59 | centre full, westmost strip empty, a separate block near the stairs | the same, the two westmost blocks move up at 08:42 |
| 11:08 | centre and canopy side still full, more people coming in from the promenade | promenade blocks move into the western part from 11:03 |
| 11:27 | last block leaving, next line coming in on the west side | last block leaves at about 11:29, the afternoon line arrives at about 11:31 |
| 12:37 | afternoon line folded through the plaza | six passes through the plaza |

- A [C105 route map](https://otaspoguide.com/19652/3/) shows the line on the Center Promenade, joined at Tsudoi Bridge. Everyone turns right at the plaza and climbs Yagura Bridge to 2F, then heads for the 2F entrance or the outdoor stairs to the corporate booths on 4F.
- A [C107 visitor](https://note.com/daifu_takehito/n/n472e5bc0eaee) marked where the line stopped on both days, was moved into the central column at 10:20 and saw the line move again at 10:50.
- At 06:55 on a C107 morning the line [already folded back on Tsudoi Bridge](https://note.com/n2y4a9n7n/n/nfc63d88b9343).

| Report | Entry | Model, foot of the stairs |
|---|---|---|
| C107 day 1, stopped at the plaza corner at 09:00 | 11:10 to 11:20 | 11:09 to 11:13 |
| C107 day 2, stopped mid-plaza at 08:40 | 11:10 | 11:03 to 11:12 |
| [C107, stood near Tsudoi Bridge](https://note.com/culmaru_toybox/n/n92aac1e1ca6a) | about 11:40 | 11:20 to 11:38 |

The walk from the stairs to the halls adds four to seven minutes. Of those climbing, 40% are sent to the corporate booths, 40% to West 1 and 2 and 20% to the South halls. These shares are assumptions.

### Early West

Early entrants [queue for a wristband](rooftop.mjs) beside the cafe on the Event Plaza, 2F, from 08:00, then wait on the roof. The reception line is eight abreast and runs back over Yagura Bridge and along the south side of the plaza, about 3,500 people at 08:00 and 5,500 in all. The roof has three lines, each four abreast. Circles wait nearest the stairs with 3,500 people and go down the West 3–4 escalators to the halls. West corporate (1,350) and South corporate (730) enter on 4F.

- The [C109 admission guide, page 18](https://www.comiket.co.jp/info-a/C109/C109CtlgNotes.pdf#page=18) gives the reception place and time, the Rooftop Exhibition Area and the 10:30 entry.
- Visitors describe three lines, from the left [circles, West corporate and South corporate](https://detail.chiebukuro.yahoo.co.jp/qa/question_detail/q12301635797). A regular estimates [4,500 to 5,000 in the circle line](https://detail.chiebukuro.yahoo.co.jp/qa/question_detail/q10323479150), the last entering at about 10:50, and 500 to 1,000 for South corporate, the last entering between 10:35 and 10:42.

| Report | Reported | Model |
|---|---|---|
| [C107, joined in front of the stairs at 07:33](https://note.com/riria0_03/n/n81c65a4bf829) | roof line by 08:42, moving at 09:40, waiting indoors at 10:00, in at 10:40 | wristband about 08:15, roof line closes up at 09:40, front indoors from 09:44, circles in from 10:30 to 10:51 |
| [C108, joined at the stairs at 08:35](https://note.com/nozanozanozak1/n/neb65b6755520) | wristband 08:50, in at about 10:40 | wristband about 08:49, in at about 10:45 |
| [C107, 08:30 at venue](https://note.com/lucky_tern173/n/n4d0d68aeb564) | in at 10:30 | in at about 10:42 |

People may leave the roof and return by 09:30. The model shows this only as a line that fills slowly.

### Afternoon

The [afternoon line](promenade.mjs) forms west of Tsudoi Bridge while the morning line is still in place. It is one line of 88-row blocks, eight abreast. It crosses Yume-no-Ohashi, turns at the far landing and comes back, using up to four lanes between the lamps and planters. About 7,000 people are waiting at 11:00, 14,500 at noon and 20,000 at 12:30, 31,000 in all on a 150,000 day. Once the morning line has gone, at about 11:30, it moves up and folds through the plaza, as in the C108 footage above. It climbs the stairs from 12:30. Latecomers join the moving tail. It clears at about 14:00.

- On C107 day one a visitor who [joined at 11:00](https://note.com/akurusan/n/n841b94ddb3e7) crossed Yume-no-Ohashi, followed the line back and stood with the tail near Konami.
- C106 visitors waited [on the bridge from 11:15](https://ashirika.com/c106_1/), moved at noon to 12:10 and entered at 12:45, and [joined at 11:20 and entered at 12:40](https://note.com/genial_rat5620/n/n5f564a2b8a8d).
- C107 day two moved [block by block](https://note.com/_ashigaya/n/n2762e211e7bb).

| C107 report | Entry | Model |
|---|---|---|
| [09:00](https://ranking.zonosite.com/2025/12/30/post-14813/) | 12:30 | 12:30 |
| [10:05](https://ranking.zonosite.com/2025/12/30/post-14813/) | 13:00 | 12:39 |
| [11:00](https://note.com/akurusan/n/n841b94ddb3e7) | 12:50 | 12:50 |
| [11:30 and 12:00](https://ranking.zonosite.com/2025/12/30/post-14813/) | 13:05 | 13:01 and 13:14 |
| [12:13](https://togetter.com/li/2645152) | 13:40 | 13:20 |
| [12:20](https://note.com/_ashigaya/n/n2762e211e7bb) | 13:20 | 13:25 |
| [12:30](https://ranking.zonosite.com/2025/12/30/post-14813/) | 13:30 | 13:30 |
| [13:00](https://ranking.zonosite.com/2025/12/30/post-14813/) | 14:00 | 13:50 |

C106 and C108 waits were shorter, so the line shrinks to about a third at 120,000 participants. A [C105 photograph](https://commons.wikimedia.org/wiki/File:Queueing_for_day_1_of_Comiket_105.jpg) shows the line on the bridge. The number of lanes and where they turn are assumptions. Of those climbing, 20% are sent to the corporate booths, 30% to West 1 and 2, 12% to the South halls and 38% to East 1 to 3. These shares are assumptions.

### Shared assumptions

Groups of 13 rows walk to the back of the line and stop. Each row follows the one in front: it slows as the gap closes, and once stopped it sets off again only after a gap opens. A column waits until the last row of the previous one has passed. The check lets about 7.7 people through per second in the East and 5.6 in the West. Wristbands are handed out at 1.6 per second and the three roof lines enter at 3.2, 2.1 and 1.2. Each check pauses for seven seconds in every 90. Each pause travels back through the line as a wave of stopping.

The rates and arrival windows were chosen to match the entry times above, so they are not an independent check. Column depth, group size, the check's position and pauses, and the seated share (88% East, 35% morning West, 80% roof, 30% afternoon) are assumptions. The U-turn on arrival, umbrellas, toilets and food stalls are left out. The visitor joins at the tail of a column chosen by arrival time and is not carried along by it. At faster clock speeds the line shortens from the back to keep to schedule.

Rows step around lamp posts and planters. The model has no outdoor stairs between the Event Plaza and the roof, so people leave the reception through the stair core and appear at its opening on the roof. They are not the same individuals.

## Fixed cameras

**Cameras** in the viewer shows the lines from eight [fixed positions](cameras.mjs). They turn but do not move.

| Camera | Why there |
|---|---|
| 1 and 2, Ariake Washington Hotel | The usual place to film the lines. [ComicMarketRecord](https://www.youtube.com/@ComicMarketRecord) streams the plaza from here, and [a C106 guest](https://note.com/hirosuke07/n/na1e7109bae22) photographed the venue and station sides |
| 3, Daiwa Roynet Hotel Ariake | [C99 stream of the line](https://www.youtube.com/watch?v=71TLVrNTh4k) |
| 6, above the roof beside the South Halls | Similar to the committee's [C107 rooftop photo](https://comiket.co.jp/info-a/C107/images/C107-1-2.jpeg), but higher |
| 4, 5, 7 and 8 | Chosen to cover the remaining lines. No regular filming spot was found for these |

Room numbers and exact window positions are unknown, apart from the solved position of camera 1.
