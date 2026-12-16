extends SceneTree

## Saves a PNG of the running game. Dev-only, never shipped.
##
##   godot --path "<repo>" --script res://tools/screenshot.gd
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --frames 40
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --layer relations
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --layer trade --hover DEU
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --layer coercion --coerce
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --orgs
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --orgs --open budget
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --council-sponsored
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --council-treaty
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --council-ratify
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --council-chair
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --event --domain presidency
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --climate --open events
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --nation LUX
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --lang fr --open budget
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --domain finances
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --domain finances --hover-domain
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --open society
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --open diplomacy
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --play DEU --open budget
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --glass-off --open budget   (G3: the panes solid, the Glass setting off)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --hover-outline RUS
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --notes
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --plant --zoom 5 --center 2.5 44.5
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --book --open calendar
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --build --open projects
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --open projects   (G3 S4 Public works "A calendrier": nothing building, every work on offer)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --works-full --open projects   (G3 S4 Public works: both slots taken, today, nothing can start)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --build --open budget
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --build --hover-project national_grid
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --campaign --open campaign
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --campaign --empty-chest --open campaign
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --campaign --open budget
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --grade --open legislature
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --grade-tabled --open legislature
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --open register
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --play GBR --open register
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --warned --open register   (opened from a region warning)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --programmes --open programmes   (a programme building, its overrun card)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --programmes --line --open programmes   (V5.4d: a drawn rail line voted, its overrun card; a line is no unit)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --draw-line start --zoom 8 --center 5.4 45.4   (V5.4d I2: the New line sheet, nothing placed)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --draw-line live --zoom 16 --center 5.4 45.4   (Lyon to Chambery, the pointer pricing a free point)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --draw-line whole --zoom 16 --center 5.4 45.4   (Lyon, Chambery, Grenoble: ready for the finance bill)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --draw-line long --zoom 12 --center 5.4 45.4   (14 points: the rows scroll, the buttons stay)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --draw-line held --zoom 16 --center 5.4 45.4   (the whole line is in the finance bill already: Add shut, the sheet says so)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --draw-line most --zoom 16 --center 5.4 45.4   (four programmes already building: Add shut, the gate's own words)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --draw-line two --zoom 3 --center 4.5 46.5   (V5.4 I-S3c: Paris, Bordeaux, Toulouse at high speed, what it changes: two openings)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --draw-line computing --zoom 3 --center 4.5 46.5   (the same before the what-if has answered)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --draw-line spine --zoom 3 --center 4.5 46.5   (the same with the High-Speed Rail Spine finished)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --draw-line many --zoom 3 --center 4.5 46.5   (Paris to Lyon by the south west: six stops, the block scrolls with the cost)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --draw-line asked --zoom 16 --center 5.4 45.4   (the line behind the Energy tab, a station order asking "Drop this line?")
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --open programmes   (G3 S4 Building in C: no programme building yet)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --inbox-away --open register   (G3 S4 Register in C: the bill's rail open beside it, the programme's dashed place)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --play DEU --open register   (pass 2 T6 on #447: the press in view with the inbox, a second register)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --play POL --open register --text 90   (pass 2 T6 on #447: the press in view)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --address --open legislature
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --sheet-polls --open legislature   (the law sheet, polls open)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --law-filter taxes: --open legislature   (shelf:words)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --queue --open legislature   (a bill in the slot, two queued; --queue-full: three; --queue-menu: a queued place's plate)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --address-again --open legislature
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --poll --open legislature
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --poll-arrived --open legislature
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --poll-address --open legislature
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --tip approval:1
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --outliner --open overview
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --tip deficit:1
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --settings
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --bid --open companies
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --failing --open companies
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --open energy --arm-energy
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --open energy --arm-energy --station pin --zoom 5 --center 2.5 46.5   (the station sheet, a pin placed, the pointer pricing another place)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --open energy --arm-energy --station abroad --zoom 5 --center 2.5 46.5   (the same, the pointer over foreign ground)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --open energy --arm-energy --station edge --zoom 5 --center 2.5 46.5   (the same, the pointer in Alsace just left of the sheet: the tag flips)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --consequence
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --election --polls-closed
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --pause-menu
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --audience-step m-money
##       (the offer of money: m-money, m-left, m-taken; the affair: m-affair, m-no, m-yes, m-end)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --file event
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --clock-mark running   (the clock at speed 2: nothing under the date)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --clock-mark player   (the player's pause: two grey lines)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --clock-mark decision   (the game holds it for a decision: amber head, the cause a link)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --clock-mark programme   (the term's offer: the cause opens the Folder; --audience is the scene's frame)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --file crossing   (the queue at the crossing: its inbox card beside its file)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --file decided    (the same file answered "Make it a summit item")
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --briefing crowded --folder-file event   (or: request, decided, news)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --request --file request
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --person-card
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --nation DEU --book-visit
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --tax
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --tax --moved
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --moved --open budget
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --moved --inbox-away --open budget   (G3 S4: the bill's rail open, the inbox put away)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --industry --open companies
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open companies
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --walked --open companies
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --walked --bill-refused --open companies
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books spending_pct_gdp:health --books-move   (a share move drafted; add --books-draft for rows beside it)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --sectors --open budget
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --sectors --slipping --open budget
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --industry --closure --failing --sector-refusal --open companies
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --closure --open companies
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --closure --buyer-back --open companies
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --closure --buyer-walked --open companies
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --closure --open sector_agriculture
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open sector_industry
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --open sector_services
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --play DEU --open sector_industry   (a yellow accent: the picked firm, a flat toggle)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --lang fr --closure --open sector_agriculture
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --fund --open region
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --fund --fund-cap --open region
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --fund --fund-running --open region
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --region-arrival
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --open region
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --play DEU --open region
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --region-sheet --open region
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --region-sheet change --open region
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --region-sites --open region   (a region with two of the player's plants, scrolled to "Your sites here")
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --region-sheet unit:hospital --open region
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --region-sheet unit:hospital --lens-building --open region
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --region-sheet unit:hospital --lens-warning --open region
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --region-sheet unit:hospital --build-here pin --open region --zoom 5 --center 2.5 46.5   (the build sheet, the pointer on Paris; "abroad": on Turin; "held": reopened on a tabled programme; "fine": the programme moved to Provence, then as "pin")
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --region-sheet unit:hospital --build-here fine --open region --zoom 5 --center 2.5 46.5   (a picked region that is not behind: accent fill under the ring)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --region-sheet unit:upper_secondary_school --build-here held --open region --zoom 5 --center 2.5 46.5   (a school, the bill already holding two for the region)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --region-sheet unit:upper_secondary_school --lens-building --build-here pin --open region --zoom 5 --center 2.5 46.5   (a build under way behind the sheet: stripes, and its year in the pointer's tag)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --b7-cards
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --b7-lapse
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --compose
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --pmb
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --pledge --open campaign
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --referendum --open legislature
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --electoral --open majority
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --senate --open legislature
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --court --open legislature
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --senate --open majority
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --region
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --city
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --diverge
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --move
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 8
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 8 --paused
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --flows --zoom 1.6
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --flows --zoom 6 --paused
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 6 --center 12.85 55.66
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 2 --center 10 49
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 3 --center 2.5 46.5
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 6 --center 5.5 51.5
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 24 --center 6.5 46.45   (the lake on the paper: Lake Geneva, the Rhone entering and leaving)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 20 --center 5.4 52.75   (the lake on the paper: the Dutch lakes, ribbons meeting them)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 24 --center 8.65 46.0   (the lake on the paper: Lake Maggiore, the Swiss-Italian border across it)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 32 --center 2.35 48.86
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 12 --center 2.35 48.86 --glass-off
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 6 --center 5.5 51.5 --net-off
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 8 --center 8 46.5 --cover-on
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 8 --center 8 46.5 --net-none
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --details --cover-on
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --details --zoom 3 --center 10 48
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --details --zoom 5 --center 10 48
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --details --zoom 7 --center 10 48.5
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --details --zoom 17 --center 4.9 51.85
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --details --zoom 20 --center 4.5 51.9
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 10 --center 2.5 47.5
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 10 --center 3.5 54
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 14 --center 3.5 54
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 10 --center 15.5 43.5
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 14 --center 13.7 45.4
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 14 --center 5.5 52.4
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 1.5 --center 2.5 46.5
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 1.7 --center 2.5 46.5
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 1.9 --center 2.5 46.5
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 2 --center 2.5 46.5   (the national line against the regions: France whole)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 8 --center 0.5 42.8   (France border: the Pyrenees)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 8 --center 7.6 48.6   (France border: the Rhine)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 8 --center 7.0 45.9   (France border: the Alps)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 8 --center 1.0 50.5   (France border: the Channel coast)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 32 --center 1.7 42.5   (France border: the Pyrenees, closest)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 32 --center 7.6 48.0   (France border: the Rhine, closest)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 32 --center 7.0 45.9   (France border: the Alps, closest)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 28 --center -0.60 45.04   (river polygons: the Gironde)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 24 --center 0.30 49.44   (river polygons: the Seine estuary)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 24 --center -2.06 47.29   (river polygons: the Loire estuary)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 9 --center 28.9 45.3   (river polygons: the lower Danube, lines)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 27 --center 28.9 45.3   (river polygons: the lower Danube, polygons)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 14 --center 30.5 50.55   (river polygons: the Kyiv reservoir outlet)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 32 --center 6.15 51.85   (river polygons: the Rhine)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 24 --center 4.45 51.73   (river polygons: Hollandsch Diep under the waterways)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 32 --center 1.8 51.0   (France border: the Channel coast, closest)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 2.1 --center 2.5 46.5
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 2.3 --center 2.5 46.5
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --zoom 2.5 --center 2.5 46.5
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --open budget --forecast-computing
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --month-closing
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --console
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --console-errors
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --perf --frames 120
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --cards 6 --open budget
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --mood 35
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --mid-term --open overview
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --programme-file offer   (or: booked)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 18 --open overview
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --open society
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 18 --open society
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 18 --open society --pick-month 0
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 18 --open society --pick-month 1
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 18 --open society --pick-month middle
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 31 --open society   (the full 24 months, the vote marked)
##     (--approval: the approval card by the portrait, closed, open, unfolded or long (twenty more causes, unfolded);
##     with no --months, month 0)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open overview --approval closed
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open overview --approval open
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open overview --approval unfolded
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open overview --approval long
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --approval open
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --goal prog_jobs_first:-0.2 --open overview
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --goal prog_jobs_first:0.5 --open overview
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --goal prog_jobs_first:-0.2 --goal prog_maastricht_letter:0.4 --open overview
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --goal prog_jobs_first:complete --goal prog_maastricht_letter:none --open overview
##     (a running goal staged a share of its way done, negative the wrong way; "none" keeps no start, "complete" is
##     delivered; repeat the flag for more goals)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --request   (add --broken-word: the askers hold evidence)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --request --broken-word
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --interrupt --speaker --open budget
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-tabled
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --passed-bill --open overview   (a queued finance bill carried: the passage under "What your decisions did")
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --bill-fell   (a finance bill with projects voted down: its verdict at the top of the inbox)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --bill-unqueued   (the same bill queued, then taken out of the queue from the order paper: the card naming what went with it)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --bill-withdrawn   (the same bill withdrawn from Finances: the card naming what went with it)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-tabled --books-draft --inbox-away   (an amendment: the tabled bill is the waterfall's first step)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-refused
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books tax_rates_pct:corporate --books-set tax_rates_pct:corporate=27 --inbox-away   (one row drafted at a rate)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-queued   (the finance bill queued behind a held slot, nothing drafted)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --fund --queue --open region   (the slot held: Start the fund greyed, its reason under it)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --warned --queue --open register   (the slot held: Build here greyed, its reason under it, the card still in the inbox)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --fund --fund-running --queue --open region
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --pause-menu --pause-ask   (Quit pressed on an unsaved game)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --people-chip government --open people
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --people-chip bench --people-pick hover --open people   (a meter want, its level on the card)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-units
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-sheet
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-autumn
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-autumn --books-sheet
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-all-taxes --inbox-away   (every tax in force, each on its row: the list scrolls)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-new-tax --inbox-away   (the autumn month, "+ New tax" pressed)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-sheet --books-force   (the document with the forced passage ticked)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-tabled --books-draft --books-move --books-document   (an amendment with a share move)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-at-vote finances   (the bill before the Assembly, projects included, opened by "Open the bill"; "legislature": by the order paper; "forced": adopted without a vote)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-refused --books-draft --books-document   (another bill holds the slot: the draft can queue)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-autumn --books-refused --books-document   (a new tax cannot queue)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-refused --books-range --books-document   (a tabling check fails behind a held slot)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-range --books-document   (refused for the range alone)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-autumn --books tax_rates_pct:vat --books-document   (an open tax editor on the page behind the document)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-long --books-document   (every line and tax drafted: the list scrolls)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-long --books-unfold --books-document   (the row of small changes opened)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-long --inbox-away   (the same draft on the bill's rail)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-long --books-unfold --inbox-away   (that row opened on the rail)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-sheet --books-surplus   (a deep pension cut: the bill ends in surplus, the chart crosses zero)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-draft --books-surplus --inbox-away   (the same on the bill's rail)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-draft --books-surplus   (the same on the folded bar, the inbox showing)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-long --books-ring --books-document   (the keyboard on the document's row of small changes: its focus ring)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-sheet --books-ring   (the same on a remove mark in the document)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-long --books-ring --inbox-away   (the same on the rail's row of small changes)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-draft --books-ring --inbox-away   (the same on a remove mark on the rail)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-autumn --books-refused   (a long refusal on the folded bar, the inbox showing: it wraps)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --books-autumn --books-refused --inbox-away   (the same on the bill's rail: it wears the folded bar's tone)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --region-about --open region
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --request-book
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --diary-booked   (G3 S2: the first request booked by a click on a free day, its appointment fresh)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --diary-busy   (--diary-booked, and two reshuffles on the same day: a busy tile)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --request --summon --open calendar   (the month page: a summons booked, the cap spent)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --book --request --open calendar --diary-page 2   (the month page two months on: a visit's travel)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --audience
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --audience --audience-step counter
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --audience --audience-step countered
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --audience --audience-step refused
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --audience --audience-step talk
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --audience --audience-step answered
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --audience --audience-step talk-only   (a want no act answers: the topics, no cards)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --audience --audience-step talk-again   (talk-only ended, a second talk audience opened)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --phone open   (or: dialed, people, spent)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --request --open people
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --request --people-pick first --open people
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --request --people-pick hover --open people
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --people-pick vacant --open people
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --request --lang fr --open people
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --open majority
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --person-card --rapport -0.1
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --dissolve-confirm
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --front-page   (or: --front-page one)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --dismiss-confirm
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --propose
##     (also promise, spent, closed, diary, save; and bargain, dates, gossip open a choice)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --term approval
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --term approval:lock:poll
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --agenda --open events
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --programme prog_jobs_first --open overview
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --sector-refusal --open sector_industry
##     (Industry runs a programme and the bigger one is picked: the refused verb says why)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --save-load
##     (the Save/Load dialog over ten real saves)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --defence --open budget
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --summit --open summit
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --subsidy --open companies
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --regulate --open companies
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --nationalise --open companies
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --corrupt --open overview
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --migrate --open economy
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open economy
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open economy --forecast-computing
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open economy --economy-vote beyond
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open economy --economy-vote now
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open economy --economy-vote last
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --open economy --economy-vote opening
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --open economy --economy-vote opening --forecast-computing
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open economy --economy-bill drafted
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open economy --economy-bill tabled
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open economy --economy-bill flat
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open economy --economy-bill tax
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open economy --economy-bill newtax
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open economy --economy-bill units
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open economy --economy-bill computing
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open economy --economy-bill drafted --economy-vote beyond
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --months 12 --open economy --economy-bill drafted --economy-vote now
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --inflate --open economy --economy-bill drafted --economy-vote last
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --unrest --open economy
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --press --open overview
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --cycle --open economy
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --inflate --open economy
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --downgrade --open budget
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --redistribute --open tax
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --invest --open companies
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --tally
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --network
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --energy
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --place
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --site
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --event --event-answered
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --interrupt --open budget
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --menu
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --open glossary
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --box DEU
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --box FRA
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --verbs DEU
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --termlimit
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --defeated
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --blank diplomacy
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --briefing calm   (G2: the read is the Presidency page)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --chief-mark   (G1: the month end, the mark and his caption)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --chief-mark --briefing crowded --lang fr
##     (also tense: a request lapsing next month; crisis: an interrupt on the desk;
##     crowded: the interrupt and three requests lapsing, so the footer shows)
##   godot --path "<repo>" --script res://tools/screenshot.gd -- --play DEU --diary-booked
##
## Exists because --headless draws nothing and the whole test suite is headless.
## Two U5a bugs -- the map's opening zoom and a window's maximum height -- were
## wrong on a 1080p screen and invisible to a green suite; both would have been
## obvious in one frame. A UI session that never looks at a frame is a UI session
## that ships whatever the layout engine happened to do.
##
## Every frame gets <frame>.json beside it, the visible Control tree with each node's script and
## rect (tools/panel_dump.gd); --bare adds <frame>_bare.png, which only panel_page.py needs.
##
## Runs windowed, not headless, on purpose: root.get_texture() is the window's own
## framebuffer, and with no rendering device there is nothing in it.

const Relations = preload("res://src/core/relations.gd")
const Opinion = preload("res://src/sim/opinion.gd")
const Strings = preload("res://src/ui/strings.gd")
const GroundCover = preload("res://src/ui/ground_cover.gd")
const InterfaceSize = preload("res://src/ui/interface_size.gd")
const SettingsPanel = preload("res://src/ui/settings_panel.gd")
const UiTheme = preload("res://src/ui/ui_theme.gd")
const Motion = preload("res://src/ui/motion.gd")
const OsCursor = preload("res://tools/os_cursor.gd")
const PanelDump = preload("res://tools/panel_dump.gd")
const Orgs = preload("res://src/sim/orgs.gd")
const BlocK = preload("res://src/sim/bloc_constants.gd")
const Council = preload("res://src/sim/council.gd")
const CouncilK = preload("res://src/sim/council_constants.gd")
const Defence = preload("res://src/sim/defence.gd")
const DefenceK = preload("res://src/sim/defence_constants.gd")
const Budget = preload("res://src/sim/budget.gd")
## V2.6b1, for --site: the flag has to ASK where the demonstration is rather than
## assume, because a nation whose register cannot single a region out has no site and
## the flag must say so instead of photographing an unringed city.
const Unrest = preload("res://src/sim/unrest.gd")
const Regions = preload("res://src/sim/regions.gd")
const Energy = preload("res://src/sim/energy.gd")
const Migration = preload("res://src/sim/migration.gd")
const Investment = preload("res://src/sim/investment.gd")
const Projects = preload("res://src/sim/projects.gd")
const Campaign = preload("res://src/sim/campaign.gd")
const CampaignK = preload("res://src/sim/campaign_constants.gd")
const Pledges = preload("res://src/sim/pledges.gd")
const Programme = preload("res://src/sim/programme.gd")
const Referendum = preload("res://src/sim/referendum.gd")
const Events = preload("res://src/sim/events.gd")
const ReferendumK = preload("res://src/sim/referendum_constants.gd")
const TaxK = preload("res://src/sim/tax_constants.gd")
const Companies = preload("res://src/sim/companies.gd")
const Industry = preload("res://src/sim/industry.gd")
const IndustryK = preload("res://src/sim/industry_constants.gd")
const EK = preload("res://src/sim/economy_constants.gd")
const FinanceBill = preload("res://src/sim/finance_bill.gd")
const Diplomacy = preload("res://src/sim/diplomacy.gd")
const Glossary = preload("res://src/ui/glossary.gd")
const Legislature = preload("res://src/sim/legislature.gd")
const Division = preload("res://src/sim/division.gd")
const Statute = preload("res://src/sim/statute.gd")
const Judiciary = preload("res://src/sim/judiciary.gd")
const Calendar = preload("res://src/sim/calendar.gd")
const Cycle = preload("res://src/sim/cycle.gd")
const CalendarK = preload("res://src/sim/calendar_constants.gd")
const Elections = preload("res://src/sim/elections.gd")

const OUT_DEFAULT := "user://screenshot.png"

## Enough frames for the theme to build, the raster to decode, and the first
## resize -- which is what triggers _fit_zoom() -- to have happened and been
## drawn. Below about ten the map is caught at zoom 1.0 mid-fit.
const FRAMES_DEFAULT := 30

## How far before the capture _apply_view() runs. Four rather than one: see the
## note at the call site -- a window opened by --open needs a frame to become
## visible and another for its panel to rebuild.
const APPLY_LEAD_FRAMES := 4

var _frames_wanted := FRAMES_DEFAULT
var _out_path := OUT_DEFAULT
## --bare: also save each frame without what tools/panel_page.py redraws.
var _bare := false
var _frame := 0

## U5c. Which map layer to capture, and which nation to hold the cursor over.
## Both exist because the layer system's one falsifiable claim -- that a
## saturated ramp survives being drawn over a satellite photograph -- can only be
## checked by looking, and there are four frames to look at rather than one.
var _layer := ""
var _hover := ""
## V5.2 b+ (R13/R12), --notes: six identical leaks, a second person's, and a long
## dispatch -- the inbox's grouping and fold.
var _notes := false
## V5.2 b+ (R1), --plant: the player's reactor in Occitanie a third built, a running
## German one, and the cursor on the player's glyph.
var _plant := false
var _site := false
var _hover_project := ""  ## U6c, a project marker rather than a nation
## V4.11c, an outline (a country drawn but not simulated). Its own flag for
## --hover-project's reason: a nation hover and an outline hover are different
## states on the map, and one flag meaning both would hide which one failed.
var _hover_outline := ""
## V4.8b. "<reading>" or "<reading>:<line>" -- opens that strip figure's tooltip
## popup through the bar's own hover handler, and the level-2 breakdown of the
## named level-1 line. A hover state no flag can reach is a popup nobody looks at.
var _tip := ""
## V4.8b. Stage one thing pinned in each outliner section (a running pinned
## programme entry, a failing major, a good short of demand, people with a
## grudge), so --open overview photographs the Presidency page's Open now with every section drawn.
var _outliner := false

## V4.8c. The settings screen up over the game, so the MESSAGES grid (thirty-six
## band pickers under the display rows) is judged at 1080 rather than argued.
var _settings := false

## V5.2 b+ (the #135 follow-up). The Dissolve card up, asked by the Majority tab's button.
var _dissolve_confirm := false

## V5.2 b+ R4. The Dismiss card up (an office row's Dismiss in People), its price in R11's words.
var _dismiss_confirm := false

## V5.2 d. The front-page card up over a hand-fed entry (the sim's trigger is
## Systems'): "full" is two papers and two runners-up, "one" a single paper -- the
## other's headline missing, as a template Content has not written yet would be.
var _front_page := ""

## V5.2 b+ R2. A simple-majority bill proposed through the Legislature's own path:
## since #173 it is TABLED, so its card says when the Assembly votes, the Legislature
## (`--open legislature`) holds its verbs, and `--dismiss-confirm` beside it prices
## the dismissal against the bill's division.
var _propose := false

## V3.1. A zoom the capture is taken at, framed on Paris like frame_probe.gd's
## samples, so a deep-zoom frame is over polygons rather than open sea. Exists
## because the cull pass's acceptance is pixel identity at fixed zooms: the
## same flag must be able to reproduce a frame exactly.
var _zoom := -1.0

## V3.1. Stops the clock for the capture. Exists because the identity frames
## caught the V1.4c date/state race class live: a capture whose frame budget
## straddles a day flip reads 02 JAN against 01 JAN and 456 pixels move for a
## reason that has nothing to do with the code under test. A capture that
## compares states must stage a frozen state.
var _paused := false
var _clock_frozen := false

## V3.4. The trade layer is the arcs' and the convoys' gate, so one flag sets it
## rather than asking the operator to remember two flags for one picture.
var _flows := false

## V3.4. Somewhere other than Paris to point --zoom at. Exists because the
## register's shortest sea crossing is DK01-SE22 (Copenhagen-Malmo, 28.4 km) and
## the dash constants were sized against a crossing twelve times longer; the look
## question cannot be asked of a frame that does not contain the edge.
var _center_lon := 0.0
var _center_lat := 0.0
var _has_center := false

## V1.3c. Impose a spread of measures before capturing, because a new game has
## none and a frame of an all-zero layer proves nothing about its ramp -- which is
## the one claim a screenshot exists to check. U5c's own falsifier was whether a
## saturated ramp survives being drawn over a satellite photograph; that question
## cannot be asked of a layer where every nation sits at the same end.
var _coerce := false

## V1.3d, and the same argument --coerce makes one session later. A new game has
## an empty council: no rule in force, nothing before the members, no penalty on
## the budget. A frame of that panel would show three "None" captions and prove
## nothing about the layout that matters -- which is the one claim a screenshot
## exists to check. This puts a rule in force, a proposal on the table, and the
## player in breach of the rule, then opens the window.
var _orgs := false

## V4.5b2 T7. One of "sponsored" | "treaty" | "ratify" | "chair": which contested-
## council state _stage_contested_council() puts the EU in before the orgs window
## opens. A string, not four bools, because the frames are mutually exclusive.
var _council_frame := ""

## V1.3f. A new game's message column is empty and a frame of nothing proves
## nothing about it -- the same argument --coerce and --orgs were each added on.
var _agenda := false

## V4.1. Choose a programme (by entry id) through the real command path before
## capturing, so the chosen-state surfaces -- the agenda's progress bars, the
## top-bar strip, the Overview's PROGRAMME rows -- have something to draw.
## --agenda alone ticks 48 months with nothing chosen, which photographs the
## empty state and none of the rows the block exists to fill.
var _programme := ""
## --goal ENTRY:SHARE, one per goal (_stage_goals).
var _goals: Array[String] = []
## --sector-refusal: Industry runs its first programme and the bigger one is picked, so the
## refused "Put it in the finance bill" shows the sim's reason (open with --open sector_industry).
var _sector_refusal := false

## Which registered window to open before capturing, by the id main.gd registered
## it under. Generic rather than a flag per panel: --orgs exists because it has to
## SET UP state the panel has nothing to show without, which is a different job
## from simply opening a window.
## V1.7a, and --coerce's argument for the fifteenth time. A campaign register is EMPTY
## outside the run-up and for every game that has not campaigned, so a frame of the
## Campaign panel on a new game shows six turnout rows at their authored constants, an
## em dash on the budget's campaign line and nothing in the field -- which is the
## absence of the feature rather than the feature. This ticks into the run-up, puts two
## efforts into the field through Campaign.execute(), and ticks again so the
## mobilisation has accrued and the bill has been billed.
var _campaign := false
## V5.2 C6, with --campaign: the governing party's chest emptied once the efforts are in
## the field, then one month run, so the frame shows the efforts stopped for money (the
## one inbox note) and every start disabled with its reason.
var _empty_chest := false
## V1.7b, and --campaign's argument in its harder form. A pledge register is empty for
## every game that has not promised anything, AND a promise that has been made but not
## yet broken renders identically to no promise at all on the row that matters. So the
## flag has to cross an election and then break something, or the frame proves nothing
## about the one thing the panel exists to show.
var _pledge := false

## V1.7c. Two flags and not one, because the session ships two verbs at two different
## bars and a frame of either proves nothing about the other. --referendum photographs
## a vote in flight on the law panel; --electoral photographs an assembly elected under
## a system the player changed, which is only visible after the NEXT legislative
## election and is therefore the slower of the two.
var _referendum := false
var _electoral := false
## V1.1e. Two flags rather than one, because the two gates are two machines and a
## single frame showing both would prove neither.
var _senate := false
var _court := false
var _event := false
var _event_answered := false
## V3.5. A SITED event -- the place suffix on the card and on the panel question is
## this block's contribution to the surface, and no earlier flag waits for one:
## `--event` stops at whatever draws first and only NOTES a missing subject.
var _climate := false

var _open := ""
## V5.1-0a. The budget forecast computes off the frame, so a frame of the budget
## window drains it first -- unless --forecast-computing asks for the frame
## before it lands. --month-closing photographs a month mid-close, the clock
## held across frames (src/ui/month_runner.gd).
var _forecast_computing := false
## R2 (the Economy page's header state): --economy-vote beyond | now | last | opening moves the vote's date (beyond the
## forecast, this month), makes the term the last, or leaves one month of history; unset, the vote is where the game puts it.
var _economy_vote := ""
## R3: --economy-bill drafted | tabled | flat | tax | newtax | units puts a finance bill on the player's table, through the Finances page's
## draft (flat: too small to see; tax: VAT up alone, so a line reads "worse"; newtax: a tabled new tax alone; units: a tabled bill of unit costs alone); computing drafts it after the forecast has landed, so the
## frame holds the line before its effect is there.
var _economy_bill := ""
var _month_closing := false
## V5.1-0b. The dev console (src/ui/dev_console.gd): --console opens it after a few
## commands, --console-errors opens its Errors tab after a logged error and a
## warning, --perf shows the overlay after one real-time month (needs --frames
## ~120: the month closes across frames and the overlay refreshes on a timer).
var _console := ""
var _perf_overlay := false
## V5.1-0c. --cards N fills the notification column with N cards (the column's
## layout and its overlap with windows are the point); --mood A sets the player's
## approval to A so the portrait card's mood icon can be read at each band.
var _cards := 0
## V5.1-c, --term id[:lock[:nested id]]: a glossary term hovered, or its plate
## locked, or a second level locked inside it (the spec's P3).
var _term := ""
var _term_card := ""
var _mood := -1.0
## --mid-term: seven months into the term with nothing chosen, the page a loaded
## game shows (the Overview's programme row, "No programme goal this term.").
var _mid_term := false
## --pick-month N|middle: the Society screen's month picked (0 is the month the term
## opened in); without it the screen shows today.
var _pick_month := ""
## V5.2-0a, --months N: N real months on the clock first, so the charts have a
## history to draw.
var _months := 0
## --approval closed|open|unfolded|long: the approval card (approval_card.gd) in that state.
var _approval := ""
## V5.2b: --request stages two audience requests through the sim's own arrival
## (Audiences._arrive; the register is the sim's); --request-book opens the Diary on the
## first one's offered days; --audience books its first free day and reaches it, so
## the scene is up.
var _request := ""
## The month page: --summon (with --request) books a summons of the first person who can be
## summoned, on their first free day, so the column lists it and the cap is spent.
var _summon := false
## --diary-page N: the Diary's grid paged N months on after it opens.
var _diary_page := 0
## G3 S2, --diary-booked: --request-book, then a click on a free day a few days on books it (fresh).
var _diary_booked := false
## --diary-busy: --diary-booked, and two more acts on the booked day.
var _diary_busy := false
## V5.3 screen 3: --file event | request opens the docked file page (--file request needs --request).
var _file := ""
## --folder-file event | request | decided | news: the Folder tab (--briefing crowded) on that file's page,
## or on the first item of the decided or news group.
var _folder_file := ""
## Rework 2 S3: --programme-file offer | booked: the term's programme file on the Folder, its offer (the
## term-start hold) or, Choose pressed on its first entry, what was booked.
var _programme_file := ""
## The clock's mark: running | player | decision | programme -- the clock the way that state leaves it.
var _clock_mark := ""
## V5.2d, with --interrupt: the crisis's card carries its speaker (Speakers.resolve at
## delivery), so the frame shows the face, name and line under the title.
var _speaker := false
## V5.2 c1c, with --request: the people asking hold evidence on the president, left
## the month before they asked, so their cards carry the broken-word line.
var _broken_word := false
## V5.3: --audience-step plays the scene on: counter (the Counter's date grid open), countered (Counter
## pressed on the field's date), refused (Refuse pressed), talk (Grant pressed: a stranger's talk),
## answered (someone known well, Grant pressed, then the first line put to them).
var _audience_step := ""
## V5.2b b3: --phone open | dialed | people -- the call dialog on a request's asker
## (open), after its one try (dialed), or on someone who asked nothing (people).
var _phone := ""
## V5.1-c2.3: open a domain through its sidebar entry (its first tab), so a frame
## shows the entry marked and the tab open -- V2.1c's --cluster, for the sidebar.
var _domain := ""
## G3 #436 pass 2: the open domain's sidebar entry under the pointer (an ON toggle hovered).
var _hover_domain := false

## V1.3e, and --orgs's argument a third time. The nation panel's refusal line only
## renders for a partner who actually refuses, and which partners refuse is the
## whole thing the interest model decides -- so a frame of the panel opened on
## nobody, or on a partner who signs, shows the absence of the line rather than the
## line. Takes the id so the frame can be aimed at a refuser.
var _nation := ""
var _lang := ""  ## --lang CODE: the interface language of the staged game (default English); "pseudo" the longer words of test_i18n_fit.gd
var _net_off := false  ## --net-off: the legend's road and river switches off (V5.4b)
var _net_none := false  ## --net-none: every network switch off, the ground alone (V5.4b)
var _details := false  ## --details: the legend's "Map details" sheet open (V5.4b legend C)
var _cover_on := false  ## --cover-on: the land-cover wash forced on (it is off by default until the legend's switch lands, V5.4b)
var _text := 100  ## --text PCT: the text size (V5.1-c2.4), 90 / 100; anything else is refused
var _play := ""  ## --play ID: the played nation of the staged game (default France)
var _defence := false

## U6a, and --coerce's argument a sixth time. A new game's diary is EMPTY inside
## its own horizon -- France's nearest dated event is sixteen months out and
## cooldowns do not exist until the player has acted -- so a frame of it shows a
## page of em dashes and a `later` footer, and proves nothing about the one thing
## the strip exists to draw. Books three acts and acts once, so the frame carries
## a booking, a kept appointment and a cooldown expiry the player never entered.
var _book := false
var _summit := false
var _interrupt := false

## V1.4a. A new game's firm register is every firm at its authored share with no
## subsidy standing, so a frame of the companies panel shows three zeroes on the
## ledger and "no support" against every firm -- which proves nothing about the row
## the panel exists to draw. Same argument --coerce, --orgs, --agenda and --defence
## each made; this is the fifth time.
var _subsidy := false

## V1.4b. Same argument once more, and this is the sixth time: a new game carries no
## `business` law, so every sector heading on the companies panel reads its plain
## caption and the law panel's `business` rows have never been proposed. A frame of
## an unregulated economy proves nothing about the row the burden draws.
var _regulate := false

## V1.4c, and the seventh time. A new game's register has nothing in public hands,
## so the companies panel reads "private" against every firm, the budget panel's
## dividend line reads an em dash, and the ledger's fourth row reads 0.000.
##
## IT APPLIES A BURDEN TOO, and that is not the --regulate flag repeated. The one
## thing ownership CONTROLS is the jobs shield, and a shield with nothing to shield
## against is a row of zeroes -- which is V1.4b's own --regulate bug, whose whole
## lesson was that a capture flag must move every figure the frame is there to
## prove. So this nationalises a firm in a sector it then regulates, and the frame
## carries the holding, the dividend, the burden and the jobs figure at once.
var _nationalise := false

## V4.7b B4. A new game's register carries no bid and no failing firm -- the
## autonomy machine draws both at hazards of 0.01/yr and 0.0003/month, so an
## unflagged capture proves only that the panel's autonomy sections stay
## silent. Both stages write the register EXACTLY as the machine writes it --
## the bid's three scalars, the failure's flag + zeroed share + window -- the
## same discipline test_industry's forced mechanics use, so the frame shows
## the rows the panel builds for the machine's own state, not a hand-shaped
## variant of it.
var _bid := false

## V4.7b B4. See _bid: stages a failing major mid-window, whose rescue row and
## the brass cluster mark are what the frame is there to prove.
var _failing := false

## V4.2 close-out. The tax panel reads live state -- the authored five plus the
## brackets lever are on a new game's register -- so unlike every staging flag
## on this list it stages NOTHING and only opens the window; the frame's claim
## is the rate-as-number rows, which is the panel's whole reason for existing.
var _tax := false
## --books ROW: the Books page with that row's editor open ("tax_rates_pct:income", "spending_pct_gdp:health");
## --books-draft: a draft on it; --books-tabled: a finance bill before the Assembly; --books-refused: another bill holds the slot.
var _books_row := ""
## --books-set ROW=RATE, as often as needed: that row drafted at that rate ("tax_rates_pct:corporate=27").
var _books_set := {}
var _books_all_taxes := false
var _books_new_tax := false
var _books_draft := false
## --books-units: --books-draft plus a fuel duty (EUR/l) and the brackets: the tray's three unit kinds, five rows.
var _books_units := false
## --books-queued: another bill holds the slot and the finance bill waits in the queue.
var _books_queued := false
## --pause-ask: with --pause-menu, a day later than the last save and Quit pressed once.
var _pause_ask := false
## --people-chip CHIP: the People roster on that chip.
var _people_chip := ""
## --books-sheet: the bill's sheet open over the Books page on the picture's draft (health +1.5, education -0.5, VAT +2).
var _books_sheet := false
var _books_move := false
## --books-autumn: the autumn month, Books page: a creation (plastic packaging tax) and an abolition (sugar drinks levy) drafted; with --books-sheet the sheet open on them.
var _books_autumn := false
## --books-document: the bill's document open on whatever the other --books flags drafted; --books-force: its force box
## ticked; --books-range: VAT past its range; --books-long: every spending line and tax in force drafted;
## --books-surplus: pensions 8 points of GDP lower drafted, enough to leave a surplus; --books-unfold: the row of
## small changes pressed open, on the rail's chart and in the document's list; --books-ring: the keyboard on that row,
## or on the first remove mark when there is none (in the document when it is open, on the rail otherwise).
var _books_document := false
## --books-at-vote DOOR: a bill with rates, a programme and two hospitals before the Assembly, its document open from that tab.
var _books_at_vote := ""
var _books_force := false
var _books_range := false
var _books_long := false
var _books_surplus := false
var _books_unfold := false
var _books_ring := false
var _books_tabled := false
var _passed_bill := false
var _bill_fell := false
var _bill_withdrawn := false
var _bill_unqueued := false
var _books_refused := false

## V5.3 a + b (docs/design/v5.3-ab.md 4.1). Moves two spending levers and two tax
## rates, uncommitted, so a frame of the Budget (--open budget) or the Tax Code
## (--tax) shows what a move shows: each lever's balance effect, the change
## column, each rate's change beside its yield, and the strip. A frame with
## nothing moved shows none of them. The Tax Code's draft rides the Budget's
## columns too, and the Budget's strip says only what its own Commit books.
var _moved := false
## G3 S4: the inbox put away before the capture, so a domain's aside (the bill's rail) shows open, not folded.
var _inbox_away := false

## V5.3 a + b step 2: the Industry tab mid-decision -- a minority stake running on
## the second major, its final price asked (#248: the In progress row's question
## and its answers, the card's "Decision due"), the first major's sector
## card open, its Act open and its first verb that can run focused (one strip).
var _industry := false
## V5.3 a + b (spec 3.1): the Budget with the health line's tile open -- its sectors'
## bars and quantities, the share move with its strip.
var _sectors := false
## #288: with --sectors, money per head down so every sector warns, with a trend drawn.
var _slipping := false
## V5.3 a + b (#251): a plant closure announced on the first major, its card and
## its answers side by side on the Industry tab's In progress strip.
var _closure := false
## #285: with --closure, the buyer came back: the one month's re-ask at the old price.
var _buyer_back := false
## #287: with --closure, the buyer walked over a counter: its one result line, BAD.
var _buyer_walked := false

## V5.3 a + b (spec 3.3 (a), #263): the Territory tab with a region opened -- its one
## problem first, then the development fund's sums, strip and Start; a fund already
## runs on the second region. With --fund-cap two more run elsewhere, the cap of
## three, and the opened region's Start is greyed with the sim's line under it.
## #281: the Industry tab the month a seller walked: its one closed line, BAD, with the hold.
var _walked := false
## With --walked: a bill on that firm adopted inside the hold: its one card in the inbox.
var _bill_refused := false
var _fund := false
## Screen 6 (the author's direction A): the worst region's sheet open beside the tinted map.
## --region-sheet [measure]: the measure the map's chips pick, "jobless" when none follows.
var _region_sheet := ""
var _region_sites := false
## --lens-building (with --region-sheet unit:<type>): a programme of that type building in the lens's
## worst region, so the frame shows the hatch and the opening year (V5.4 A1).
var _lens_building := false
## --build-here <pin|abroad|held|fine> (with --region-sheet and --open region): the build sheet, see _stage_build_here().
var _build_here := ""
## --lens-warning (with --region-sheet unit:<type>): the regional warning's card waiting for the open region, so the list
## shows "Leave it" under the open row beside "Build here" (V5.4 A1).
var _lens_warning := false
## --region-about: the Regions tab with its About rows unfolded (#400 pass 2: the rows in the
## narrowest host a row has).
var _region_about := false
## --save-load: the Save/Load dialog with ten real saved games, enough for its list's scroll bar.
var _save_load := false
## Rework 1, --people-pick first | vacant | hover: the People roster with a line focused and
## its verbs under it -- the first line of "Needs you", or the health office left vacant;
## hover is the first line focused AND its person card up, as a pointer resting on it puts it.
var _people_pick := ""
var _fund_cap := false
## With --fund: the region with the running fund opened, its line since it began.
var _fund_running := false
## The worst region's quiet card in the inbox (src/ui/region_arrival.gd).
var _region_arrival := false
## V5.3 B7: the bill, treaty, council and called-event cards in the inbox (--b7-cards),
## or the called event lapsed to its note (--b7-lapse).
var _b7 := ""

## The bill's two decisions (V5.3 b, step 5): "grade", "grade-tabled", "address" or "address-again".
var _law_verbs := ""
## The order paper (V5.3 screen 4): "queue", "queue-full" or "queue-menu".
var _queue := ""
## The catalogue's shelf and search (V5.3 screen 4): "shelf:words", either side may be empty.
var _law_filter := ""
## The law sheet with its polls open ("Poll it" pressed on every law): --sheet-polls.
var _sheet_polls := false
## A poll on a bill: "poll" (bought, out), "poll-arrived" or "poll-address".
var _poll := ""

## V4.2 close-out. A draft the machine has parked renders NOWHERE on the law
## panel -- ns.draft_bills reaches the UI only through the briefing popup ("In
## drafting: N months" is the one place a draft's months_left is on screen) --
## so this drafts through Statute.draft() itself, opens the legislature window,
## and shows the briefing over the parked draft through main.gd's own handler
## body. NOT ticked afterwards: the countdown is the frame's claim, and a
## ticked draft is a composed one.
var _compose := false

## V4.2 close-out. The assembly's in-tray is empty on a new game -- the lobby
## draw is 0.02/month AND needs a burdened sector, the backbench draw 0.08 --
## so an unflagged capture photographs the empty early-return this panel's
## _endorse_refusal comment calls the reachable-refusal frame. Stages ONE lobby
## bill the machine's own way, on the --bid discipline: the burden through the
## ONE applier (never ticked), then the lobby body's own selectors into the
## very _table_bill() call _lobby() makes -- only the Cycle hazard draw is
## skipped, which is staging state rather than luck. NOT ticked: with
## PMB_MONTHS_TO_VOTE at 1, a ticked bill is a divided one and the row is gone.
var _pmb := false

## V1.5a, and the eighth time. A new game's quality stock sits EXACTLY on its own
## reference for all ten nations -- that is the property the whole session rests on --
## so the overview's two service lines are deliberately silent on frame 1 and a capture
## with no flag proves only that they stay quiet. This is the flag that makes them speak.
##
## It passes the corruption law rather than poking `ns.corruption`, so the frame proves
## the sixth effect channel dispatches as well as that the readout draws. And it ticks
## far enough for the STOCK to have moved off its reference: at QUALITY_CONVERGENCE the
## first month's move is ~2 % of the gap, which rounds to the same two decimals the
## panel prints -- a frame captured at month 1 would show a live corruption level
## against an unchanged quality figure and look like the readout was broken.
var _corrupt := false

## V1.5b, and the ninth flag. The economy panel's dependency line is never silent -- a
## country has an age structure on frame 1 -- but the figure it leads with is a
## DEVIATION, and on frame 1 that deviation is exactly 0.0 for all ten nations. So an
## unflagged capture proves the caption renders and proves nothing about whether the
## drift reaches it, which is the same argument --corrupt made one session ago and
## --coerce three blocks before that.
##
## Passes the migration law rather than poking `ns.migration_stance`, so the frame is
## evidence that the widened effects.society channel dispatches and not only that the
## label draws. Ticks far enough for the SHARES to have travelled: the drift is a
## fraction of a point a year, so a frame at month 1 would show a live stance against
## an unchanged ratio and look like the readout was broken.
var _migrate := false

## V1.5c: run a budget bad enough that the unions walk out, and hold the clock until
## they have. Both halves of the session need it -- the economy panel's unrest caption
## is SILENT below a grievance of 0.05, so an unflagged capture proves the caption
## compiles and nothing else, and the message card only exists in a month an act fires.
var _unrest := false
var _press := false
var _cycle := false
var _inflate := false
var _downgrade := false
var _redistribute := false
var _invest := false
var _build := false
var _works_full := false
## Register slice 2: the register opened from the start's region warning (its card's Open), and
## a programme of that warning voted with its overrun card posted (the Programmes tab).
var _warned := false
var _programmes := false
## V5.4d: with --programmes, the staged programme is a voted drawn line, not a unit order.
var _line := false
## V5.4d I2: "start", "live", "whole", "held" or "most" -- a line being drawn.
var _draw_line := ""
## "pin", "abroad" or "edge": a place picked on the armed station sheet, the pointer elsewhere.
var _station := ""
## V5.1-d1a (G6): the energy tab's first order armed, through the panel's own signal.
var _arm_energy := false
## V5.1-d1b (G10): a quiet event answered through the Events window, then its month
## closed by the clock, so the consequence card is in the inbox.
var _consequence := false

## V2.2b, and a pair of flags that photograph a VIEW rather than a mutation: the
## register is static content, so there is no state to stage and the frame is the
## whole point. --region proves the Region panel builds and its five-column
## ledger fits. --city drives the map's own route end to end -- centred and
## zoomed past CITY_MIN_ZOOM on Paris, the cross hovered so the frame carries the
## hover label, and the City panel opened through open_city() exactly as main.gd's
## click lambda does it.
var _region := false
var _city := false

## V2.5. A frame of a register at month 1 shows the import and nothing this session
## built -- the whole quantity is a DIVERGENCE, and at month 1 it is exactly what
## data/regions/ says. Ten years is what makes the moved column readable.
var _diverge := false
var _election := false
## V5.3: the pause menu open over the map -- a dimmed modal, the backdrop's other frame.
var _pause_menu := false
## V5.1-d1b2 (G4): an election reached through the month end stops on the polls
## closing; --election and --tally press its Continue unless this keeps the beat.
var _polls_closed := false
## V5.1-d1b2 (G9): the head of government's card, pinned as a click on the name pins it.
var _person_card := false
var _briefing := ""  # V5.3-0: the monthly briefing card, in a situation (calm, tense, crisis)
var _chief_mark := false  # G1: the month end only -- the mark and the caption, the read left closed
## V5.2 pre-gate B (RECORD 5), --rapport X: the card's person carries rapport X.
var _rapport := 0.0
## V5.1-d4, --box ID / --verbs ID: the country box a left click opens on ID, or the
## verb menu a right click opens -- through the map's own signal / the box itself.
var _box := ""
var _verbs := ""
## V5.1-d1b2 (G13): the clicked nation's meeting verb pressed, so the row is booked.
var _book_visit := false

## V3.6, the thirty-first flag: the front door. Boots menu.tscn instead of
## main.tscn and photographs the plate -- the real MapView over its month-0
## viewer state under the scrim. No clock exists in the menu, so --paused is
## accepted but a no-op there, and every main-scene staging flag is ignored.
var _menu := false

## V3.6, the thirty-second flag: the tally's two states (election night's
## count since V4.9b). Stages the June 2029
## double election (41 months -- the May 2027 presidential plate has no seats,
## so no bars), captures the plate mid-count, then finishes the tally the way a
## click does and captures it settled. The election pauses the clock itself, so
## the second frame cannot cross a day flip.
var _tally := false
var _tally_shot := 0

## V2.7, the twenty-sixth flag: ten years so the network term has moved the
## shares the accessibility column reads, the Region panel open on the league
## table where the new column lives.
var _network := false

## V2.8, the twenty-seventh flag: two plants of different branches ordered
## through Energy.execute(), ticked past the shorter build so the frame shows a
## running station AND one under construction, then the Energy panel -- which
## opens at the TOP of its scroll, because this flag is about the mix and the
## fleet (V1.6e's per-flag direction).
var _energy := false

## V2.8, the twenty-eighth flag: plants ON the map and the placement reticle
## armed, so the frame shows both halves of the click. France fit rather than the
## Europe fit, because two 5px glyphs at the whole-planet zoom prove nothing.
var _place := false

## V2.6a. `--migrate` is taken (V1.5b's migration LAW) and `--diverge` is taken
## (V2.5's region divergence), so this is `--move`. Ten years of a live
## MIGRATION_RATE moves the same quantity `--diverge` measures at a level below
## it -- the City panel's ranked list is the frame this flag exists to
## photograph, so it opens the LIST view rather than any one city's detail.
var _move := false

## V1.6 playability audit, and the first two flags that photograph a DEFECT rather
## than a feature. Both are cited from docs/playability-audit.md, because a claim
## about what the player sees needs a frame behind it and neither of these is
## reachable from any existing flag.
##
## --defeated forces the executive verdict the player loses on. The whole point is
## the FOOTER: election_panel builds Continue only in the not-defeated branch, so
## the frame should show a plate with nothing to press. Forced rather than played
## into, because losing honestly takes eleven years and the bug is in the branch,
## not in the road to it.
var _defeated := false

## --blank <window id> opens a window, presses the panel's OWN Close, and opens it
## again. Three of the eleven panels hide their content on that button while
## window_manager.open() only ever shows the FRAME, so the second open is the
## capture that matters: an empty frame the player cannot get back.
var _blank := ""

## V1.6 audit, V1. Stands the player on the last month of their last permitted
## term and lets Elections.tick_month() produce the notice itself, rather than
## building the plate by hand -- the whole finding was that this path rendered
## nothing, so a frame is only evidence if the sim is what produced it.
var _termlimit := false
var _main


## V4.11c. Hover an outline the way a cursor would: the first point of a coarse
## grid over the VISIBLE map that the outline test answers with this id, so the
## readout lands on screen at any zoom (a centroid of Russia sits off it).
## V4.8b, for --outliner. Writes the registers the outliner reads, the way
## tests/test_outliner.gd stages them, so the frame is the window with every
## section populated.
## The monthly briefing: the term's programme chosen first (its offer would hold a line
## of its own), then the situation's cause, then the month's end through its driver
## (G1: the mark and the caption), then -- unless --chief-mark -- the read the player
## opens from the mark (G2: the Presidency page), or the Folder with --folder-file.
## The start's region warning through the month's end (the inbox card), then its Open; with
## --programmes, that warning's programme voted with its overrun card posted.
func _stage_the_warning() -> void:
	var state = _main._state
	var ns = state.player()
	var notes: Array = []
	preload("res://src/sim/unit_warnings.gd").tick(state, ns, _main._loader, int(state.year) * 12 + int(state.month), notes)
	if notes.is_empty():
		return
	preload("res://src/ui/briefing_driver.gd").month_end(_main, {"units": notes})
	var note: Dictionary = notes[-1]
	# The card's own Open, the player's road: the card stays in the inbox beside the register.
	var opens: Dictionary = _main.get_meta(preload("res://src/ui/register_warning.gd").CARDS, {})
	for card in opens:
		if String(opens[card].get("region", "")) == String(note["region"]) and String(opens[card].get("type", "")) == String(note["type"]):
			_main._hud.inbox.card_action.emit(card, 0)
	if not _programmes:
		return
	var UK = preload("res://src/sim/units_constants.gd")
	if _line:
		_vote_a_line()
		return
	var row := {"type": String(note["type"]), "op": UK.OP_BUILD, "rows": [{"region": String(note["region"]), "units": 4}]}
	var p: Dictionary = preload("res://src/sim/unit_build.gd").open(state, ns, _main._loader, row)
	var now := int(state.year) * 12 + int(state.month)
	p["ask"] = {"kind": "overrun", "posted": now, "due": now + UK.UNIT_OVERRUN_WINDOW_MONTHS, "default": UK.OVERRUN_PAY,
		"eur_m": float(_main._loader.unit_types[String(note["type"])]["overrun_share"]) * float(p["capital_month_eur_m"]) * int(p["months_left"])}


## V5.4d I2: a line being drawn, its stretches traced here rather than over frames.
func _stage_draw_line() -> void:
	for node in _main.get_children():
		if node.has_method("commit") and node.has_method("is_open"):
			node.open()
			var draft = node.draft
			var city := func(id: String) -> void: draft.add_city(id)
			# "held": the same whole line is in the finance bill already; "most": the programmes at once are all taken.
			if _draw_line == "held":
				for id in ["FRK_lyon", "FRK_chambery", "FRK_grenoble"]:
					city.call(id)
				while not draft.step(1000000):
					pass
				node.commit()
				node.open()
				draft = node.draft
				city = func(id: String) -> void: draft.add_city(id)
			if _draw_line == "most":
				for i in 4:
					_main._state.player().unit_programmes.append({"state": "building"})
			var national := _draw_line in ["two", "computing", "spine", "many"]
			if national:
				draft.set_mode("high_speed")
				var stops := ["FR1_paris", "FRI_bordeaux", "FRJ_toulouse"]
				if _draw_line == "many":
					stops = ["FR1_paris", "FRB_tours", "FRI_bordeaux", "FRJ_toulouse", "FRJ_montpellier",
						"FRL_marseille", "FRK_lyon"]
				for id in stops:
					city.call(id)
				if _draw_line == "spine":
					_main._state.player().projects["high_speed_rail"] = {"months_left": 0, "done": true}
			elif _draw_line != "start":
				city.call("FRK_lyon")
				city.call("FRK_chambery")
			if _draw_line in ["whole", "asked", "held", "most"]:
				city.call("FRK_grenoble")
			if _draw_line == "long":
				for k in 11:
					draft.add_point(Vector2(4.5 + 0.18 * k, 45.0 + 0.12 * (k % 2)))
				city.call("FRK_grenoble")
			while not draft.step(1000000):
				pass
			if _draw_line == "live":
				var at: Vector2 = _main._map_view.lonlat_to_screen(6.35, 45.52)
				node._on_hovered(at)
				while not draft.step(1000000):
					pass
				node._tag()
			node.sheet.refresh()
			# The what-if runs a unit a frame: all of it here, or none for the computing state.
			if _draw_line == "computing":
				node.sheet.set_process(false)
			else:
				node.sheet.finish_changes()
			if _draw_line == "asked":
				_main._windows.open("energy")
				_main._energy_panel.order_armed.emit(String(_main._loader.energy_actions[0].id))
			return
	push_error("screenshot: --draw-line found no line mode")


## The armed station sheet with a place picked (Lyon) and the pointer on another, or abroad (Turin).
func _stage_station() -> void:
	var map = _main._map_view
	var at := func(lon: float, lat: float) -> Vector2: return map.lonlat_to_screen(lon, lat)
	_main._station._on_clicked(at.call(4.83, 45.76))
	var move: Vector2 = at.call(7.68, 45.07) if _station == "abroad" else at.call(-1.7, 48.1)
	if _station == "edge":
		map.pan_by(Vector2(_main._station.sheet.global_position.x - 30.0 - at.call(7.7, 48.55).x, 0.0))
		move = at.call(7.7, 48.55)
	_main._station._on_hovered(move)


## Build here from the staged region sheet (--region-sheet unit:<type>): the build sheet on that type and region,
## two units, the pointer over another region ("pin") or abroad ("abroad").
func _stage_build_here() -> void:
	var NeedLens = preload("res://src/ui/need_lens.gd")
	var type_id: String = NeedLens.type_of(_region_sheet) if NeedLens.is_lens(_region_sheet) else ""
	var region := String(_main._windows.content("region")._game.open_region)
	var build: Node = _main.get_node("UnitBuildMode")
	build.open_units(type_id, region, preload("res://src/ui/register_warning.gd").warning_month(type_id, region, _main))
	build.sheet.count_stepped.emit(1)
	if _build_here == "held":
		build.order()
		build.open_units(type_id, region)
	if _build_here == "fine":
		build._on_clicked(_main._map_view.lonlat_to_screen(5.37, 43.3))
	var move := Vector2(7.68, 45.07) if _build_here == "abroad" else Vector2(2.35, 48.86)
	build._on_hovered(_main._map_view.lonlat_to_screen(move.x, move.y))


## A two-section high-speed line, tabled and voted, its overrun posted: the register's line row (V5.4d).
func _vote_a_line() -> void:
	var state = _main._state
	var ns = state.player()
	var UK = preload("res://src/sim/units_constants.gd")
	var LK = preload("res://src/sim/lines_constants.gd")
	var all := {"plain": 0.0, "rolling": 0.0, "hills": 0.0, "tunnel": 0.0, "water": 0.0}
	var sections: Array = []
	for leg in [["FRK_lyon", "FRK_chambery", {"plain": 88.0, "tunnel": 14.0}, {"FRK": 102.0}, {"FRA": 102.0}],
			["FRK_chambery", "ITC1_turin", {"hills": 103.0, "tunnel": 57.0}, {"FRK": 80.0, "ITC1": 80.0}, {"FRA": 80.0, "ITA": 80.0}]]:
		var km := all.duplicate()
		km.merge(leg[2], true)
		sections.append({"from": leg[0], "to": leg[1], "km": km, "items": [{"kind": "tunnel", "km": float(km["tunnel"])}],
			"km_region": leg[3], "km_nation": leg[4]})
	var row := {"kind": LK.KIND_LINE, "type": "high_speed", "op": UK.OP_BUILD, "path": [10, 11, 12], "sections": sections}
	var FinanceBill = preload("res://src/sim/finance_bill.gd")
	var FinanceRows = preload("res://src/sim/finance_rows.gd")
	if not bool(FinanceBill.table(state, _main._loader, {FinanceRows.UNITS: [row]}).get("tabled", false)):
		push_error("screenshot: --line did not table")
		return
	FinanceRows.apply(state, _main._loader, ns, ns.tabled_bill["finance"])
	ns.tabled_bill = {}
	var p: Dictionary = ns.unit_programmes[-1]
	p["overrun"] = {"month": int(p["voted"])}
	preload("res://src/ui/register_warning.gd").arrive(_main, {"units": preload("res://src/sim/unit_build.gd").tick_month(state, _main._loader)})


func _stage_briefing() -> void:
	var Driver = preload("res://src/ui/briefing_driver.gd")
	var state = _main._state
	var ns = state.player()
	var offer: Array = preload("res://src/sim/programme.gd").available(state, ns, _main._loader)
	if not offer.is_empty():
		_main._on_programme_chosen(String(offer[0]["id"]))
	var now := int(state.year) * 12 + int(state.month)
	if _briefing == "crisis" or _briefing == "crowded":
		var ev = _main._loader.events[0]
		var entry := {"event_id": String(ev.id), "event_name": ev.event_name, "months_left": 2,
			"interrupt": true, "severity": 3, "category": ev.category}
		ns.event_queue.append(entry)
		preload("res://src/ui/desk_cards.gd").push(_main, ev, entry)
	if _briefing == "tense" or _briefing == "crowded":
		var asking := 3 if _briefing == "crowded" else 1
		for person in _main._loader.people[String(ns.id)]:
			if asking == 0:
				break
			if String(person.kind) == "politician" and String(person.id) != preload("res://src/sim/president.gd").leader_id(ns):
				ns.audience_requests.append({"id": "%s|%d" % [person.id, now], "person_id": String(person.id),
					"object": "programme:none", "stance": "sponsor", "arrived_month": now - 1, "deadline_month": now + 1,
					"status": "pending", "date": {}, "resolved_month": -1})
				asking -= 1
		preload("res://src/ui/audience_driver.gd").refresh(_main)
	Driver._games[_main.get_instance_id()]["pending"] = {}
	Driver.month_end(_main, {})
	if not _chief_mark:
		Driver.read(_main)
	if _folder_file != "":
		var panel = _main._events_panel
		match _folder_file:
			"event", "request":
				var line := {"kind": "crisis", "subject": String(_main._loader.events[0].id)} if _folder_file == "event" \
					else {"kind": "request", "subject": String(load("res://src/sim/audiences.gd").pending(ns)[0]["id"])}
				panel.show_file(Driver.file_of(_main, line))
			_:
				panel.show_group(_folder_file)
		_main._windows.open("events")


func _stage_the_outliner() -> void:
	var loader = _main._loader
	var ns = _main._state.player()
	for entry in loader.programme:
		if bool(entry.get("pinned", false)):
			ns.programme.append({
				"entry_id": String(entry["id"]), "chosen_term": 0, "months_live": 0,
				"status": "active", "concluded_term": -1, "concluded_term_month": -1,
			})
			break
	var major = Companies.majors_of(loader, ns.id)[0]
	var live: Dictionary = ns.companies.get(major.id, {})
	live["failed"] = true
	live["rescue_months_left"] = 3
	ns.companies[major.id] = live
	var good_id := String(loader.commodity_goods.keys()[0])
	ns.commodity_state = {"demand": {good_id: 100.0}, "output": {good_id: 12.0}, "trade": {good_id: 0.0}}
	var ids: Array = loader.person_by_id.keys()
	ids.sort()
	for i in 3:
		ns.person_grudges[String(ids[i])] = 0.5 - 0.1 * i
	ns.person_loyalty[String(ids[3])] = -0.4


## --goal: register rows written straight in (choose() takes one set a term, on its first day), each start set so
## today's figure has come the asked share of the way. A figure already past the goal cannot be staged that way.
func _stage_goals() -> void:
	var ns = _main._state.player()
	ns.programme = []
	ns.programme_chosen_term = int(ns.terms_served)
	for spec in _goals:
		var parts := spec.split(":")
		var terms: Dictionary = Programme.terms_of(_main._loader, parts[0])
		if terms.is_empty() or parts.size() != 2 or is_equal_approx(parts[1].to_float(), 1.0):  # 1 leaves no distance
			printerr("--goal: '%s' is not ENTRY:SHARE" % spec)
			continue
		var row := {"entry_id": parts[0], "chosen_term": int(ns.terms_served), "months_live": 3,
			"status": "active", "concluded_term": -1, "concluded_term_month": -1}
		if parts[1] == "complete":
			row.merge({"status": "complete", "concluded_term": int(ns.terms_served),
				"concluded_term_month": int(ns.months_in_term)}, true)
		elif parts[1] != "none":
			var share := float(parts[1])
			var goal := float(terms["goal_value"])
			row["start"] = (float(Programme.progress_of(ns, terms)["current_value"]) - share * goal) / (1.0 - share)
		ns.programme.append(row)
	_main._windows.mark_all_dirty()
	_main._update_top_bar()


## V4.8b, for --tip. The bar is refreshed first (a tip exists only after a
## refresh), then the hover goes through the same handler the label's mouse
## signal calls, so the frame is the popup a player's pointer produces.
func _stage_tip() -> void:
	var parts := _tip.split(":")
	var bar = _main._hud.top_bar
	bar.refresh(_main._state, _main._clock, _main._loader)
	if not bar._figure_values.has(parts[0]):
		push_error("screenshot: --tip '%s' is not a strip reading" % parts[0])
		return
	bar._on_figure_entered(parts[0], bar._figure_values[parts[0]])
	bar._popup.tick(bar._popup.OPEN_DELAY_S + 0.01)
	if parts.size() > 1:
		bar._popup.line_entered(int(parts[1]))


## V5.1-c, for --term. The hover and the locks go through the calls the rich line
## makes (glossary_tip.gd's enter / click), at the card body's first word, so the
## frame is the chain a pointer opens there.
func _stage_term() -> void:
	var parts := _term.split(":")
	var body: Control = _main._hud.inbox._bodies[_term_card]
	var at := Rect2(body.get_global_rect().position + Vector2(12, 9), Vector2(1, 18))
	var tips = _main._stack.tips
	if parts.size() < 2:
		tips.enter(parts[0], at, 0)
		tips.tick(tips.OPEN_DELAY_S + 0.01)
		return
	tips.click(parts[0], at, 0)
	tips.plate_entered(1)


## The second level, two frames later: the first plate has been placed by then
## (glossary_tip.gd's refit), as it has when a pointer reaches a term inside it.
func _stage_term_nested() -> void:
	var tips = _main._stack.tips
	var first: Rect2 = tips.plate(1).get_global_rect()
	tips.click(_term.split(":")[2], Rect2(first.position + Vector2(40, 60), Vector2(1, 18)), 1)
	tips.plate_entered(2)


## Written into the register the order verb writes (energy.gd's "order" entry),
## at a city of the region, then hovered the way --hover-outline hovers.
func _stage_plants() -> void:
	var map = _main._map_view
	var state = _main._state
	var mine := ""
	for nation_id in [String(state.player_nation_id), "DEU"]:
		var ns = state.nations[nation_id]
		var region = _main._loader.regions[nation_id][0]
		for candidate in _main._loader.regions[nation_id]:
			if candidate.region_name == "Occitanie":
				region = candidate
		var at: Vector2 = region.cities[0].lonlat
		var own: bool = nation_id == String(state.player_nation_id)
		ns.plant_seq += 1
		var id := "nuclear_epr#%d" % ns.plant_seq
		ns.plants[id] = {"source_id": "nuclear_epr", "region_id": region.id, "lon": at.x, "lat": at.y,
			"months_left": 80 if own else 0, "done": not own, "connection": 1.0}
		if own:
			mine = id
	if "_hovered_plant" in map:
		var entry: Dictionary = state.player().plants[mine]
		map._hovered_plant = [String(state.player_nation_id), mine]
		map._hover_screen = map._lonlat_to_screen(float(entry["lon"]), float(entry["lat"]))
	map.queue_redraw()


func _stage_outline_hover() -> void:
	var map = _main._map_view
	var view: Rect2 = map.visible_lonlat_rect()
	var steps := 60
	for ix in range(1, steps):
		for iy in range(1, steps):
			var pt := view.position + Vector2(view.size.x * ix / steps, view.size.y * iy / steps)
			if map._nation_at_lonlat(pt) == "" and map._outline_at_lonlat(pt) == _hover_outline:
				map._hovered_outline = _hover_outline
				map._hover_screen = map._lonlat_to_screen(pt.x, pt.y)
				map.queue_redraw()
				return
	printerr("--hover-outline: %s is not under any visible point" % _hover_outline)


## --text takes only the sizes the Settings row offers (SettingsPanel.TEXT_SCALES, as percents): a frame at 130 shows a size no
## player can pick, so it is refused rather than shot. "" when fine, else the message. Static so a test can call it.
static func text_pct_refusal(raw: String) -> String:
	var allowed: Array[int] = []
	for scale in SettingsPanel.TEXT_SCALES:
		allowed.append(roundi(scale * 100.0))
	if raw.is_valid_int() and allowed.has(raw.to_int()):
		return ""
	return "--text %s is not a text size the game offers (allowed: %s)" % [raw, ", ".join(allowed.map(func(a: int) -> String: return str(a)))]


func _init() -> void:
	# Nothing here needs the real pointer (tools/os_cursor.gd), so the window goes
	# off screen: a capture must not sit on the author's desk or catch their mouse.
	OsCursor.quiet_window()
	# V4.9a. Every staged state is captured SETTLED: a window opened a frame
	# before the capture would otherwise be caught mid-fade. Motion itself is
	# judged from tools/motion_frames.gd's sequence captures, not from here.
	Motion.override = 0
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--frames" and i + 1 < args.size():
			_frames_wanted = int(args[i + 1])
		elif args[i] == "--out" and i + 1 < args.size():
			_out_path = args[i + 1]
		elif args[i] == "--bare":
			_bare = true
		elif args[i] == "--layer" and i + 1 < args.size():
			_layer = args[i + 1]
		elif args[i] == "--notes":
			_notes = true
		elif args[i] == "--plant":
			_plant = true
		elif args[i] == "--hover" and i + 1 < args.size():
			_hover = args[i + 1].to_upper()
		elif args[i] == "--hover-project" and i + 1 < args.size():
			# Its own flag rather than a second meaning for --hover, which
			# uppercases its argument for nation ids while a project id is
			# lowercase -- one flag with two case rules is a flag that fails
			# silently on whichever half you did not think of.
			_hover_project = args[i + 1]
		elif args[i] == "--hover-outline" and i + 1 < args.size():
			_hover_outline = args[i + 1].to_upper()
		elif args[i] == "--tip" and i + 1 < args.size():
			_tip = args[i + 1]
		elif args[i] == "--outliner":
			_outliner = true
		elif args[i] == "--settings":
			_settings = true
		elif args[i] == "--dissolve-confirm":
			_dissolve_confirm = true
		elif args[i] == "--dismiss-confirm":
			_dismiss_confirm = true
		elif args[i] == "--front-page":
			_front_page = args[i + 1] if i + 1 < args.size() and not args[i + 1].begins_with("--") else "full"
		elif args[i] == "--propose":
			_propose = true
		elif args[i] == "--zoom" and i + 1 < args.size():
			_zoom = float(args[i + 1])
		elif args[i] == "--center" and i + 2 < args.size():
			_center_lon = float(args[i + 1])
			_center_lat = float(args[i + 2])
			_has_center = true
		elif args[i] == "--flows":
			_flows = true
		elif args[i] == "--paused":
			_paused = true
		elif args[i] == "--coerce":
			_coerce = true
		elif args[i] == "--orgs":
			_orgs = true
		elif args[i] in ["--council-sponsored", "--council-treaty", "--council-ratify", "--council-chair"]:
			_council_frame = String(args[i]).trim_prefix("--council-")
		elif args[i] == "--agenda":
			_agenda = true
		elif args[i] == "--sector-refusal":
			_sector_refusal = true
		elif args[i] == "--programme" and i + 1 < args.size():
			_programme = args[i + 1]
		elif args[i] == "--goal" and i + 1 < args.size():
			_goals.append(args[i + 1])
		elif args[i] == "--defence":
			_defence = true
		elif args[i] == "--book":
			_book = true
		elif args[i] == "--summit":
			_summit = true
		elif args[i] == "--interrupt":
			_interrupt = true
		elif args[i] == "--subsidy":
			_subsidy = true
		elif args[i] == "--regulate":
			_regulate = true
		elif args[i] == "--nationalise":
			_nationalise = true
		elif args[i] == "--bid":
			_bid = true
		elif args[i] == "--failing":
			_failing = true
		elif args[i] == "--tax":
			_tax = true
		elif args[i] == "--books" and i + 1 < args.size():
			_books_row = args[i + 1]
		elif args[i] == "--books-autumn":
			_books_autumn = true
		elif args[i] == "--books-all-taxes":
			_books_all_taxes = true
		elif args[i] == "--books-new-tax":
			_books_new_tax = true
		elif args[i] == "--books-sheet":
			_books_sheet = true
		elif args[i] == "--books-document":
			_books_document = true
		elif args[i] == "--books-at-vote" and i + 1 < args.size():
			_books_at_vote = args[i + 1]
		elif args[i] == "--books-force":
			_books_force = true
		elif args[i] == "--books-range":
			_books_range = true
		elif args[i] == "--books-long":
			_books_long = true
		elif args[i] == "--books-surplus":
			_books_surplus = true
		elif args[i] == "--books-unfold":
			_books_unfold = true
		elif args[i] == "--books-ring":
			_books_ring = true
		elif args[i] == "--books-move":
			_books_move = true
		elif args[i] == "--books-set" and i + 1 < args.size():
			_books_set[args[i + 1].get_slice("=", 0)] = float(args[i + 1].get_slice("=", 1))
		elif args[i] == "--books-draft":
			_books_draft = true
		elif args[i] == "--books-units":
			_books_draft = true
			_books_units = true
		elif args[i] == "--passed-bill":
			_passed_bill = true
		elif args[i] == "--bill-unqueued":
			_bill_unqueued = true
		elif args[i] == "--bill-withdrawn":
			_bill_withdrawn = true
		elif args[i] == "--bill-fell":
			_bill_fell = true
		elif args[i] == "--books-tabled":
			_books_tabled = true
		elif args[i] == "--books-refused":
			_books_refused = true
		elif args[i] == "--books-queued":
			_books_queued = true
		elif args[i] == "--pause-ask":
			_pause_ask = true
		elif args[i] == "--people-chip" and i + 1 < args.size():
			_people_chip = args[i + 1]
		elif args[i] == "--compose":
			_compose = true
		elif args[i] == "--pmb":
			_pmb = true
		elif args[i] == "--corrupt":
			_corrupt = true
		elif args[i] == "--migrate":
			_migrate = true
		elif args[i] == "--unrest":
			_unrest = true
		elif args[i] == "--press":
			_press = true
		elif args[i] == "--cycle":
			_cycle = true
		elif args[i] == "--inflate":
			_inflate = true
		elif args[i] == "--downgrade":
			_downgrade = true
		elif args[i] == "--redistribute":
			_redistribute = true
		elif args[i] == "--invest":
			_invest = true
		elif args[i] == "--build":
			_build = true
		elif args[i] == "--works-full":
			_works_full = true
		elif args[i] == "--warned":
			_warned = true
		elif args[i] == "--line":
			_line = true
		elif args[i] == "--draw-line" and i + 1 < args.size():
			_draw_line = args[i + 1]
		elif args[i] == "--programmes":
			_programmes = true
		elif args[i] == "--station" and i + 1 < args.size():
			_station = args[i + 1]
		elif args[i] == "--arm-energy":
			_arm_energy = true
		elif args[i] == "--consequence":
			_consequence = true
		elif args[i] == "--campaign":
			_campaign = true
		elif args[i] == "--empty-chest":
			_empty_chest = true
		elif args[i] == "--pledge":
			_pledge = true
		elif args[i] == "--referendum":
			_referendum = true
		elif args[i] == "--electoral":
			_electoral = true
		elif args[i] == "--senate":
			_senate = true
		elif args[i] == "--court":
			_court = true
		elif args[i] == "--event":
			_event = true
		elif args[i] == "--climate":
			_climate = true
		elif args[i] == "--event-answered":
			_event_answered = true
		elif args[i] == "--region":
			_region = true
		elif args[i] == "--city":
			_city = true
		elif args[i] == "--diverge":
			_diverge = true
		elif args[i] == "--network":
			_network = true
		elif args[i] == "--energy":
			_energy = true
		elif args[i] == "--place":
			_place = true
		elif args[i] == "--site":
			_site = true
		elif args[i] == "--move":
			_move = true
		elif args[i] == "--election":
			_election = true
		elif args[i] == "--polls-closed":
			_polls_closed = true
		elif args[i] == "--person-card":
			_person_card = true
		elif args[i] == "--chief-mark":
			_chief_mark = true
			_briefing = "calm" if _briefing == "" else _briefing
		elif args[i] == "--briefing":
			_briefing = args[i + 1] if i + 1 < args.size() and not args[i + 1].begins_with("--") else "calm"
		elif args[i] == "--rapport" and i + 1 < args.size():
			_rapport = float(args[i + 1])
		elif args[i] == "--box" and i + 1 < args.size():
			_box = args[i + 1].to_upper()
		elif args[i] == "--verbs" and i + 1 < args.size():
			_verbs = args[i + 1].to_upper()
		elif args[i] == "--book-visit":
			_book_visit = true
		elif args[i] == "--menu":
			_menu = true
		elif args[i] == "--pause-menu":
			_pause_menu = true
		elif args[i] == "--tally":
			_tally = true
			# V4.9b: the count is motion, so this flag alone turns it back on --
			# the mid-count frame is the point of the capture.
			Motion.override = 1
		elif args[i] == "--people-pick" and i + 1 < args.size():
			_people_pick = args[i + 1]
		elif args[i] == "--open" and i + 1 < args.size():
			# The Budget tab retired into the Books page (Finances slice 5): its old flag opens the page that holds its rows.
			_open = "finances" if args[i + 1] == "budget" else args[i + 1]
		elif args[i] == "--inbox-away":
			_inbox_away = true
		elif args[i] == "--moved":
			_moved = true
		elif args[i] == "--industry":
			_industry = true
		elif args[i] == "--sectors":
			_sectors = true
		elif args[i] == "--slipping":
			_slipping = true
		elif args[i] == "--closure":
			_closure = true
		elif args[i] == "--buyer-back":
			_buyer_back = true
		elif args[i] == "--buyer-walked":
			_buyer_walked = true
		elif args[i] == "--walked":
			_walked = true
		elif args[i] == "--bill-refused":
			_bill_refused = true
		elif args[i] == "--save-load":
			_save_load = true
		elif args[i] == "--region-about":
			_region_about = true
		elif args[i] == "--region-sites":
			_region_sites = true
		elif args[i] == "--region-sheet":
			var next := String(args[i + 1]) if i + 1 < args.size() else ""
			_region_sheet = next if not next.begins_with("--") and next != "" else "jobless"
		elif args[i] == "--build-here" and i + 1 < args.size():
			_build_here = args[i + 1]
		elif args[i] == "--lens-building":
			_lens_building = true
		elif args[i] == "--lens-warning":
			_lens_warning = true
		elif args[i] == "--fund":
			_fund = true
		elif args[i] == "--fund-cap":
			_fund_cap = true
		elif args[i] == "--fund-running":
			_fund_running = true
		elif args[i] == "--region-arrival":
			_region_arrival = true
		elif args[i] in ["--b7-cards", "--b7-lapse"]:
			_b7 = String(args[i]).trim_prefix("--b7-")
		elif args[i] in ["--grade", "--grade-tabled", "--address", "--address-again"]:
			_law_verbs = String(args[i]).trim_prefix("--")
		elif args[i] == "--sheet-polls":
			_sheet_polls = true
		elif args[i] == "--law-filter" and i + 1 < args.size():
			_law_filter = String(args[i + 1])
		elif args[i] in ["--queue", "--queue-full", "--queue-menu"]:
			_queue = String(args[i]).trim_prefix("--")
		elif args[i] in ["--poll", "--poll-arrived", "--poll-address"]:
			_poll = String(args[i]).trim_prefix("--")
		elif args[i] == "--economy-vote" and i + 1 < args.size():
			_economy_vote = args[i + 1]
		elif args[i] == "--economy-bill" and i + 1 < args.size():
			_economy_bill = args[i + 1]
		elif args[i] == "--forecast-computing":
			_forecast_computing = true
		elif args[i] == "--month-closing":
			_month_closing = true
		elif args[i] == "--console":
			_console = "console"
		elif args[i] == "--console-errors":
			_console = "errors"
		elif args[i] == "--mid-term":
			_mid_term = true
		elif args[i] == "--pick-month" and i + 1 < args.size():
			_pick_month = args[i + 1]
		elif args[i] == "--speaker":
			_speaker = true
		elif args[i] == "--broken-word":
			_broken_word = true
		elif args[i] == "--summon":
			_summon = true
		elif args[i] == "--diary-page" and i + 1 < args.size():
			_diary_page = int(args[i + 1])
		elif args[i] == "--diary-booked" or args[i] == "--diary-busy":
			_diary_booked = true
			_diary_busy = args[i] == "--diary-busy"
			_request = "--request-book"
		elif args[i] == "--request" or args[i] == "--request-book" or args[i] == "--audience":
			_request = args[i] if _request != "--audience" else _request
		elif args[i] == "--folder-file" and i + 1 < args.size():
			_folder_file = args[i + 1]
		elif args[i] == "--programme-file" and i + 1 < args.size():
			_programme_file = args[i + 1]
		elif args[i] == "--clock-mark" and i + 1 < args.size():
			_clock_mark = args[i + 1]
		elif args[i] == "--file" and i + 1 < args.size():
			_file = args[i + 1]
		elif args[i] == "--audience-step" and i + 1 < args.size():
			_audience_step = args[i + 1]
			_request = "--audience"
		elif args[i] == "--phone" and i + 1 < args.size():
			_phone = args[i + 1]
			_request = "--request"
		elif args[i] == "--months" and i + 1 < args.size():
			_months = int(args[i + 1])
		elif args[i] == "--approval" and i + 1 < args.size():
			_approval = args[i + 1]
		elif args[i] == "--cards" and i + 1 < args.size():
			_cards = int(args[i + 1])
		elif args[i] == "--term" and i + 1 < args.size():
			_term = args[i + 1]
		elif args[i] == "--mood" and i + 1 < args.size():
			_mood = float(args[i + 1])
		elif args[i] == "--perf":
			_perf_overlay = true
		elif args[i] == "--domain" and i + 1 < args.size():
			_domain = args[i + 1]
		elif args[i] == "--hover-domain":
			_hover_domain = true
		elif args[i] == "--defeated":
			_defeated = true
		elif args[i] == "--termlimit":
			_termlimit = true
		elif args[i] == "--blank" and i + 1 < args.size():
			_blank = args[i + 1]
		elif args[i] == "--nation" and i + 1 < args.size():
			_nation = args[i + 1].to_upper()
		elif args[i] == "--lang" and i + 1 < args.size():
			_lang = args[i + 1]
		elif args[i] == "--text" and i + 1 < args.size():
			var refusal := text_pct_refusal(args[i + 1])
			if refusal != "":
				push_error("screenshot: " + refusal)
				quit(2)
				return
			_text = int(args[i + 1])
		elif args[i] == "--play" and i + 1 < args.size():
			_play = args[i + 1].to_upper()
		elif args[i] == "--net-off":
			_net_off = true
		elif args[i] == "--net-none":
			_net_none = true
		elif args[i] == "--cover-on":
			_cover_on = true
		elif args[i] == "--details":
			_details = true
		elif args[i] == "--glass-off":
			UiTheme.set_glass(false)  # before the first theme is built, as the setting does at boot

	# Before anything is built: tr() text is the language it was built in.
	if _lang == "pseudo":
		ProjectSettings.set_setting("internationalization/pseudolocalization/expansion_ratio", 0.35)
		TranslationServer.pseudolocalization_enabled = true
		TranslationServer.reload_pseudolocalization()
	elif _lang != "" and not Strings.set_language(_lang):
		push_error("screenshot: language '%s' is not offered" % _lang)
	# Before the first theme is built, as the settings file sets it at boot.
	UiTheme.set_text_scale(_text / 100.0)
	if _menu:
		_main = load("res://src/ui/menu.tscn").instantiate()
	else:
		_main = load("res://src/ui/main.tscn").instantiate()
		if _play != "":
			_main.pending_player_id = _play
	root.add_child(_main)
	OsCursor.quiet_window()  # the menu's _ready applied the saved window mode just now
	# The interface size, as the menu applies it at boot: main.tscn booted directly has no
	# menu, and without this a 2560x1440 frame shows the 1080p canvas x1.33.
	InterfaceSize.apply(root)


## V5.1-0b. The dev console's states, staged through its own run_command() the way
## an agent drives it. --perf starts a real-time month at frame 3 so the runner has
## a cost table by the time the capture is taken.
func _stage_console() -> void:
	var console: Control = _main.get_node("DevConsole")
	if _perf_overlay and _frame == 3:
		console.run_command("perf on")
		var clock: Node = _main._clock
		while clock.day < clock._days_in_month(clock.month, clock.year):
			clock.advance_one_day()
		clock.paused = false
		clock._process(1.0 / clock.SPEED_DAYS_PER_SECOND[clock.speed - 1])
	if _frame != _frames_wanted - 2:
		return
	match _console:
		"console":
			for line in ["help", "get me.deficit_pct_gdp", "set me.assembly_seats 600", "skip 1", "get me.assembly_seats", "event nonsense"]:
				console.run_command(line)
			console.toggle()
		"errors":
			push_error("staged for the screenshot: an error")
			push_warning("staged for the screenshot: a warning")
			console.show_errors()


func _process(_delta: float) -> bool:
	OsCursor.quiet_window()  # again each frame: the saved settings may re-centre it
	# Frame 1, and NOT in _init(): main's @onready vars do not exist while
	# _init runs -- the first version froze the clock there, read a Nil, and
	# the game silently ran on (three of eight identity captures crossed a day
	# flip before the flag ever bit). Frame 1 is still inside the first
	# accumulated second, so no day can have flipped ahead of the freeze.
	# The menu has no clock to freeze and no _clock property to read.
	if _paused and not _menu and not _clock_frozen:
		_clock_frozen = true
		_main._clock.paused = true
	_frame += 1
	# Several frames before the capture, not one, and V1.3g is why. A panel refreshes
	# in its own _process and returns early while it is not visible, so a window
	# OPENED by --open has not rebuilt itself when the very next frame is captured:
	# --defence --open budget showed an em dash on a live 0.498 bill, and the state
	# was provably correct at the time. One frame was enough for a window that was
	# already open, which is why every flag before this one got away with it.
	#
	# Not at _init() either, for the original reason: the map has to have been laid
	# out and fitted before a lon/lat can be turned into the screen point the hover
	# needs, and the legend has to have run _ready() to be told anything.
	# The menu stages nothing -- its plate is built in _ready() and static.
	if _frame == _frames_wanted - APPLY_LEAD_FRAMES and not _menu:
		_apply_view()
	# Two frames ahead: the panel states what it proposes, the projections run to
	# the end, and the settled panel redraws in time for the capture.
	if _frame == _frames_wanted - 2 and _pick_month != "" and not _menu:
		var society = _main._polling_panel
		var count: int = society._months.size()
		society.pick_month(count / 2 if _pick_month == "middle" else int(_pick_month))
		if count == 0:
			push_error("--pick-month needs --open society")
	if _frame == _frames_wanted - 2 and not _menu and not _forecast_computing and _main._windows.is_open("economy"):
		_main._windows.frame("economy")._content._process(0.0)
		_main._windows.frame("economy")._content._forecast.drain()
		if _economy_bill == "computing":
			_draft_the_bill()
			_main._windows.frame("economy")._content.mark_dirty()
	if _frame == _frames_wanted - 2 and not _menu and not _forecast_computing 			and _main._windows.is_open("finances"):
		_main._windows.frame("finances")._content._process(0.0)
		_main._windows.frame("finances")._content._forecast.drain()
	# One frame ahead: real time reaches the 1st, and the capture lands while the
	# month is still closing (it takes ten frames or more).
	if _month_closing and _frame == _frames_wanted - 1 and not _menu:
		var clock: Node = _main._clock
		while clock.day < clock._days_in_month(clock.month, clock.year):
			clock.advance_one_day()
		clock.paused = false
		clock._process(1.0 / clock.SPEED_DAYS_PER_SECOND[clock.speed - 1])
	if (_console != "" or _perf_overlay) and not _menu:
		_stage_console()
	if _term.split(":").size() > 2 and _frame == _frames_wanted - 2 and not _menu:
		_stage_term_nested()
	if _audience_step == "m-yes" and _frame == _frames_wanted - 8 and not _menu:
		_flirt_said_and_redrawn()
	if _audience_step == "talk-again" and _frame == _frames_wanted - 6 and not _menu:
		_open_a_second_talk()
	if _audience_step in ["counter", "answered", "m-no", "m-yes"] and _frame == _frames_wanted - 2 and not _menu:
		_open_audience_pick()
	if _queue == "queue-menu" and _frame == _frames_wanted - 3 and not _menu:
		_open_the_queue_menu()
	if _frame == 3 and not _menu:
		for n in _cards:
			_main._hud.inbox.push("Card %d" % (n + 1), "A notification body long enough to wrap onto a second line in the column.")
		if _months > 0:
			_tick_months(_months)
			_main._windows.mark_all_dirty()
		# The queue's road: tabled at the first close, divided at the second.
		if _passed_bill:
			preload("res://src/sim/bill_queue.gd").add(_main._state, {"finance": {"tax_rates_pct": {"vat": 0.5}, "spending_pct_gdp": {"infrastructure": 0.3}}})
			_tick_months(2)
			_main._windows.mark_all_dirty()
		if _bill_fell or _bill_withdrawn or _bill_unqueued:
			_stage_a_fallen_bill()
		if _request != "":
			_stage_requests()
		if _file != "":
			_stage_a_file()
		if _audience_step != "":
			_stage_audience_step()
		if _phone != "":
			_stage_phone()
		if _mid_term:
			_main._state.player().months_in_term = 7
			_main._enforce_term_start_programme()
			_main._windows.mark_all_dirty()
		if _programme_file != "":
			preload("res://src/ui/programme_file.gd").open(_main)
			if _programme_file == "booked":
				_main._events_panel._refresh()
				_main._events_panel.primary_action().pressed.emit()
				_main._events_panel.mark_dirty()
		if _clock_mark != "":
			_stage_clock_mark()
		if _mood >= 0.0:
			_main._state.player().overall_approval_pct = _mood
			_main._hud.portrait_card.refresh()
		if _term != "":
			# No row of data/ marks a term yet (Content's step 4), so the frame's
			# card does, with the term first: the anchor is the body's first word.
			var word := Glossary.term(_term.split(":")[0])
			_term_card = _main._hud.inbox.push("The glossary", "[g=%s]%s[/g] is underlined: point at it for what it means." % [
				_term.split(":")[0], word.left(1).to_upper() + word.substr(1)])
	# One frame ahead, after the settled page rebuilt its rows and --inbox-away showed the rail.
	if _books_ring and _frame == _frames_wanted - 1 and not _menu:
		_ring_a_link()
	if _frame < _frames_wanted:
		return false

	# V3.6: the tally's two frames. First the plate mid-fill, then the skip --
	# through _gui_input, the same entry a real click takes -- and two frames
	# on, the settled plate. Writing both costs one run instead of two.
	# Gated on not _menu: the menu has no _election_panel, and a --menu --tally
	# combination would otherwise dereference it every frame after the first
	# shot and never quit (the V3.6 review's minor).
	if _tally and not _menu:
		if _tally_shot == 0:
			if not _write_frame(_out_path, "mid-tally"):
				return true
			_tally_shot = 1
			var ev := InputEventMouseButton.new()
			ev.pressed = true
			ev.button_index = MOUSE_BUTTON_LEFT
			_main._election_panel._gui_input(ev)
			return false
		if _frame < _frames_wanted + 2:
			return false
		if not _write_frame(_final_path(), "tally settled"):
			return true
		quit(0)
		return true

	if not _write_frame(_out_path, ""):
		return true
	quit(0)
	return true


## Grabs the framebuffer and saves it, the tree dump beside it. Returns false (having quit) when the
## grab or the dump failed -- run windowed, not --headless.
func _write_frame(path: String, note: String) -> bool:
	var image := root.get_texture().get_image()
	if image == null:
		printerr("no framebuffer -- run windowed, not --headless")
		quit(1)
		return false
	var error := image.save_png(path)
	if error != OK:
		printerr("could not write %s: %d" % [path, error])
		quit(1)
		return false
	var suffix := " (%s)" % note if note != "" else ""
	print("wrote %s (%dx%d, interface %s, canvas %s)%s" % [ProjectSettings.globalize_path(path), image.get_width(), image.get_height(),
		root.content_scale_factor, root.get_visible_rect().size, suffix])
	if not PanelDump.new().write(root, path, _bare):
		quit(1)
		return false
	return true


## The settled tally's own file, beside the mid-fill one.
func _final_path() -> String:
	return _out_path.get_basename() + "_final.png"


## Drives the map through its public surface rather than synthesising input:
## set_layer() and the hover fields are the same methods the legend and a
## headless test use, so this tool captures the real code path.
func _apply_view() -> void:
	if _main == null or _main._map_view == null:
		return
	if _zoom > 0.0:
		# The camera surface the minimap and the headless tests drive, via the
		# tool's usual reach into _main; zoom_by() would need an anchor in
		# screen space, and a capture wants an absolute zoom anyway.
		_main._map_view._zoom = clampf(_zoom, _main._map_view.min_zoom(), _main._map_view.MAX_ZOOM)
		if _has_center:
			_main._map_view.center_on_lonlat(_center_lon, _center_lat)
		else:
			_main._map_view.center_on_lonlat(2.35, 48.86)
	if _flows and _layer == "":
		# Routed through --layer's own variable rather than calling set_layer()
		# here, so the flag also gets that path's legend sync: the legend's
		# road/ferry key is one of the things a flows frame exists to judge, and
		# a legend left on POLITICAL over a TRADE map would be the frame lying.
		_layer = "trade"
	if _coerce:
		_impose_a_spread()
	if _orgs:
		_open_the_council()
	if _council_frame != "":
		_stage_contested_council()
	if _agenda:
		_run_the_agenda()
	if _programme != "":
		_choose_a_programme()
	if not _goals.is_empty():
		_stage_goals()
	if _sector_refusal:
		var stops: Array = preload("res://src/ui/sector_programme.gd").stops(_main._loader, "industry")
		_main._state.player().sector_investment["industry"] = {"intensity": float(stops[1]["intensity"]), "capital": 0.0}
		var tab = _main._windows.content("sector_industry")
		tab._prog_pick = stops.size() - 1
		tab.mark_dirty()
	if _defence:
		_stand_up_an_alliance()
	if _book:
		_fill_the_diary()
	if _summit:
		_stage_a_summit()
	if _subsidy:
		_subsidise_a_firm()
	if _regulate:
		_regulate_a_sector()
	if _nationalise:
		_nationalise_a_firm()
	if _outliner:
		_stage_the_outliner()
	if _settings:
		_main._settings_panel.show()
	if _propose:
		for law in _main._loader.laws:
			if String(law.majority) == "simple":
				_main._law_panel.run_proposal(law)
				break
	if _dismiss_confirm:
		# Rework 1: the removal's card is the People roster's (an office row's Dismiss).
		var verbs = _main._people_panel._verbs
		verbs.sync(_main._state, _main._loader)
		verbs.dismiss("defence")
	if _dissolve_confirm:
		var button = _main._government_panel._dissolve_button
		button.sync(_main._state, _main._state.player())
		button._on_pressed()
	if not _front_page.is_empty():
		_stage_front_page(_front_page)
	if _bid:
		_open_a_bid()
	if _failing:
		_fail_a_major()
	if _tax:
		_open_the_tax_code()
	if _books_row != "" or not _books_set.is_empty() or _books_all_taxes or _books_new_tax or _books_draft or _books_tabled or _books_refused or _books_queued or _books_sheet or _books_autumn or _books_move or _books_document or _books_range or _books_long or _books_surplus or _books_unfold or _books_ring:
		_stage_the_books()
	if _moved:
		_move_the_levers()
	if _industry:
		_stage_the_industry_tab()
	if _slipping:
		var drifting = _main._state.player()
		drifting.sector_drift["base_gdp_per_head"] = float(drifting.gdp_eur_bn) / float(drifting.population) * 1.5
		drifting.sector_drift["history"] = {"hospitals": [5.34, 5.3, 5.22, 5.1, 4.9, 4.7, 4.45]}
		_main._windows.mark_all_dirty()  # the Books page reads the drift when it is built: build it again with the staged drift
	if _sectors:
		_main._windows.frame("finances")._content.open_row("spending_pct_gdp", "health")
		_main._windows.frame("finances")._content.mark_dirty()
	if _closure:
		var ns = _main._state.player()
		var major = Companies.majors_of(_main._loader, ns.id)[0]
		preload("res://src/sim/closures.gd")._announce(ns, major, ns.companies[major.id], 0.2,
			_main._loader.closure_rule, _main._state.year * 12 + _main._state.month)
		_main._companies_panel.mark_dirty()
		_main._update_top_bar()  # the sidebar's count and the sector tab's hourglass
		_main._windows.mark_all_dirty()
	if _fund:
		_stage_a_fund()
	if _books_at_vote != "":
		_stage_the_bill_at_vote()
	if _region_sites:
		_stage_the_region_sites()
	if _region_sheet != "":
		_stage_the_region_sheet()
	if _save_load:
		# Real saves (real date stamps), in the run's own user dir: "quicksave", a 64-letter name and eight more.
		for slot in ["quicksave", "a".repeat(64)] + range(8).map(func(n: int) -> String: return "sauvegarde rapide du mandat %d" % n):
			_main._on_save_requested(slot)
		_main._save_load_panel.mark_dirty()
		_main._save_load_panel.show()
	if _region_about:
		_main._windows.content("region")._about_open = true
		_main._windows.content("region").mark_dirty()
	if _region_arrival:
		preload("res://src/ui/region_arrival.gd").check(_main)
	if _b7 != "":
		_stage_b7()
	if _buyer_back:
		_stage_a_buyer_back()
	if _buyer_walked:
		_stage_a_buyer_walked()
	if _walked:
		_stage_a_walk()
	if _law_verbs != "":
		_stage_the_law_verbs()
	if _queue != "":
		_stage_the_queue()
	if _sheet_polls:
		for law in _main._loader.laws:
			preload("res://src/ui/law_sheet.gd")._open[String(law.id)] = true
	if _law_filter != "":
		_main._law_panel._laws._filters.set_filter(_law_filter.get_slice(":", 0), _law_filter.get_slice(":", 1))
	if _poll != "":
		_stage_a_poll()
	if _compose:
		_draft_a_bill()
	if _pmb:
		_lobby_a_bill()
	if _corrupt:
		_corrupt_the_state()
	if _migrate:
		_tighten_migration()
	if _unrest:
		_provoke_the_unions()
	if _press:
		_muzzle_the_press()
	if _cycle:
		_run_into_a_recession()
	if _inflate:
		_overheat_the_economy()
	if _downgrade:
		_lose_the_markets()
	if _redistribute:
		_soak_the_rich()
	if _invest:
		_back_the_biggest_sector()
	if _build or _works_full:
		_break_ground(_build)
	if _warned or _programmes:
		_stage_the_warning()
	if _draw_line != "":
		_stage_draw_line()
	if _region:
		_open_the_partition()
	if _election:
		_stage_the_election()
	if _pause_menu:
		_main._open_pause_menu()
		if _pause_ask:
			_main._clock.day += 1
			for button in _main._pause_menu._ways_out:
				if (button as Button).text == tr("Quit"):
					(button as Button).pressed.emit()
			if not _main._pause_menu.warns():
				push_error("screenshot: --pause-ask asked nothing; the frame shows the plain menu")
	if _people_chip != "":
		_main._people_panel._pick_chip(_people_chip)
	if _tally:
		_stage_the_tally()
	if _diverge:
		_let_the_regions_diverge()
	if _network:
		_show_the_network()
	if _energy:
		_show_the_energy()
	if _place:
		_place_the_plants()
	if _move:
		_let_the_people_move()
	# V2.6b2: the campaign stages BEFORE --site zooms, so --campaign --site photographs
	# the ring that is actually on the map -- the meeting city of an effort in the
	# field -- rather than ticking past the staged run-up to find a demonstration.
	if _campaign:
		_open_the_campaign()
		if _empty_chest:
			_empty_the_chest()
	if _site:
		_site_the_demonstration()
	if _city:
		_point_at_the_capital()

	if _pledge:
		_make_and_break_a_promise()
	if _referendum:
		_call_a_referendum()
	if _electoral:
		_reform_the_ballot()
	if _senate:
		_lose_the_senate()
	if _court:
		_lose_the_court()
	if _event:
		_put_a_crisis_on_the_desk()
	if _climate:
		_put_a_sited_crisis_on_the_desk()
	if _event_answered:
		_answer_a_crisis()
	if _nation != "":
		# Through main.gd's own click path rather than by poking the panel, so the
		# frame captures what a click produces.
		_main._on_nation_clicked(_nation)
	if _open != "":
		_main._windows.open(_open)
		if _diary_page > 0:
			_main._calendar_panel._process(0.0)
			_main._calendar_panel._grid.page_by(_diary_page)
		# B14: open() silently no-ops on an id that was never registered, so a
		# stale help-text id photographed the plain map while the operator
		# believed they had captured a surface. The frame is still written --
		# evidence is evidence -- but the empty capture is made unmissable.
		if not _main._windows.is_open(_open):
			push_error("screenshot: --open '%s' matched no registered window; valid ids: %s" % [
				_open, ", ".join(PackedStringArray(_main._windows.panel_ids())),
			])
	if _economy_vote != "":
		_stage_the_vote()
	if _economy_bill != "":
		_stage_the_bill()
	if _people_pick != "":
		_stage_a_people_pick()
	# After --open: the domain's first tab replaces whatever --open opened.
	if _domain != "":
		_main._hud.sidebar.navigate.emit(_domain)
		if _hover_domain:
			# A pushed motion over the entry once it is laid out -- never a warp of the real cursor.
			_main.get_tree().create_timer(0.3).timeout.connect(func() -> void:
				var entry: Control = _main._hud.sidebar._entries[_domain]
				var motion := InputEventMouseMotion.new()
				motion.position = entry.get_global_rect().get_center()
				motion.global_position = motion.position
				entry.get_viewport().push_input(motion))
	# After the domain: a decision arrives over a tab already open, as in play --
	# staged before it, the tab's opening put the slid inbox away again.
	if _interrupt:
		_stage_an_interrupt()
	if _book_visit:
		for action in _main._loader.diplomatic_actions:
			if action.opens_meeting:
				_main._nation_panel._on_act(action)
				_main._nation_panel.mark_dirty()
				break
	if _box != "" or _verbs != "":
		for child in _main._stack.get_children():
			if child.has_method("show_verbs"):
				if _box != "":
					_main._map_view.nation_clicked.emit(_box)
				else:
					child.show_verbs(_verbs)
				# Where the box opens: it places itself at the pointer plus OFFSET. The
				# pointer used to be warped to (900, 380) first; that dragged the author's
				# real cursor across their screen, so set the box's position directly.
				# Only the country box places itself that way; the audience's verb row also
				# answers to show_verbs and has no OFFSET.
				if child.has_method("_show_by_pointer"):
					child.position = Vector2(900, 380) + child.OFFSET
	if _briefing != "":
		_stage_briefing()
	if _person_card:
		var pm := String(_main._state.player().pm_person_id)
		if _rapport != 0.0:
			_main._state.player().person_rapport[pm] = _rapport
		_main._stack.tips.person_click(pm, Rect2(640, 220, 1, 16))
	if _approval == "long" and not _main._state.history.is_empty():
		var last: Dictionary = _main._state.history[-1]
		var split: Dictionary = Opinion.causes_of(last)
		if not split.is_empty():
			for i in 20:
				var points := (0.1 + i * 0.01) * (1.0 if i % 2 == 0 else -1.0)
				split["rows"]["direct:source_%02d" % i] = points
				split["target"] = float(split["target"]) + points  # the rows still sum to it
			last["approval_causes"] = split
	if _approval in ["open", "unfolded", "long"]:
		var card = _main._hud.portrait_card.card
		card.show_card()
		if _approval != "open" and card.fold_button != null:
			card.fold_button.pressed.emit()
	if _arm_energy and not _main._loader.energy_actions.is_empty():
		_main._energy_panel.order_armed.emit(String(_main._loader.energy_actions[0].id))
	if _station != "":
		_stage_station()
	if _build_here != "":
		_stage_build_here()
	if _consequence:
		_answer_and_close_the_month()
	if _layer != "":
		_main._map_view.set_layer(_layer)
		# WITH the state and the viewer, exactly as main.gd:733 calls it. Without
		# them the trade branch of show_layer() falls back to MapLayers.stops(),
		# whose TRADE entry is a deliberately empty literal because that layer's
		# stops are DERIVED from the viewer's partner count -- so every --layer
		# trade frame this tool ever took photographed a ramp legend with no ramp
		# rows in it, which is not the legend a player sees. Inherited from V1.3f.
		_main._hud.map_legend.show_layer(
			_main._map_view.layer(), _main._state, _main._map_view.viewer_id(),
			_main._loader.nation_name(_main._map_view.viewer_id())
		)
	var switches: Dictionary = _main._hud.map_legend.switches()
	if _cover_on:
		GroundCover.on = true
		(switches["cover"] as CheckBox).button_pressed = true  # the sheet's box and words agree with it
		# The class map decodes in ~600 ms on a worker; 150 frames can pass faster than that, so wait.
		GroundCover.finish_now()
	if _net_none:
		for row_id in switches:
			if row_id != "cover":
				(switches[row_id] as CheckBox).button_pressed = false
	if _net_off:
		for row_id in ["road", "river"]:
			(switches[row_id] as CheckBox).button_pressed = false
	if _details:
		_main._hud.map_legend.sheet.open_beside(_main._hud.map_legend)
	# EVERY setup flag above writes sim state behind panels that have already
	# refreshed, and a panel refreshes once per dirty flag. Hiding a window frame
	# does NOT clear the child panel's own `visible`, so every panel consumes its
	# one refresh on frame 1 and never rebuilds -- --defence --open budget showed an
	# em dash against a live 0.498 bill for exactly that reason, and --coerce and
	# --orgs have been getting away with it only because they open a panel whose
	# figures they happen not to change. Marked here, in main.gd's own idiom.
	_mark_panels_dirty()
	if _hover != "":
		_main._map_view._hovered_id = _hover
		_main._map_view.queue_redraw()
		_main._hud.map_legend.show_hover(
			_hover, _main._state, _main._map_view.viewer_id()
		)
	if _hover_project != "":
		# Set on the control the way --hover does, because a marker layer is the
		# one thing a headless suite structurally cannot check and a hover state
		# no flag can reach is a frame nobody ever looks at.
		_main._map_view._hovered_project = _hover_project
		_main._map_view.queue_redraw()
	if _hover_outline != "":
		_stage_outline_hover()
	if _inbox_away:
		_main._hud.inbox.slide_out()
		_main._hud.inbox.hide()
	if _notes:
		var inbox = _main._hud.inbox
		for n in 6:
			inbox.push("A leak", "Apolline Delcour briefs against the government.")
		inbox.push("A leak", "Gilles Aubertin briefs against the government.")
		inbox.push("Industrial action", "Grievance stands at 40 of 100 after the strike in the north. Output will carry it for months, and the unions say they will be back. The ministry expects the next round before the summer recess.")
	if _plant:
		_stage_plants()
	if _tip != "":
		_stage_tip()
	if _term_card != "":
		_stage_term()
	if _blank != "":
		_blank_a_window()
	if _termlimit:
		_serve_out_the_last_term()
	if _defeated:
		_lose_the_office()


## Tick the world forward until the nine have acted enough to fill the message
## column, then card what they did. V1.3f.
##
## Through main.gd's own monthly path rather than by pushing cards directly: the
## thing being looked at is whether the filter in _card_foreign_acts() lets
## anything through and whether the column overflows its slot, and a tool that
## called push() itself would capture a frame the game cannot produce.
##
## Runs the clock's callback rather than the clock, because the clock advances on
## real time and a screenshot tool has a handful of frames.
func _run_the_agenda() -> void:
	var state = _main._state
	if state == null:
		return
	_tick_months(48)


## V4.1. Through Programme.choose() itself -- the command path the panel's CHOOSE
## button drives -- rather than by poking the register, so the frame is evidence
## of what a choice produces (the strip lights, the bars fill, the Overview rows
## appear). A handful of months first so the register has live progress to read.
## The id is the tool's argument, so no surface hand-writes it.
func _choose_a_programme() -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()
	var result: Dictionary = Programme.choose(state, ns, _programme, _main._loader)
	if not result.get("applied", false):
		printerr("--programme: choose('%s') refused: %s" % [_programme, result])
		return
	_tick_months(3)


## One measure at each legend stop, so the captured frame shows the whole ramp
## rather than one point on it. Written straight into the register, the way
## tools/coercion_probe.gd does -- this is a dev tool looking at pixels, not a
## test of the command path, and going through Diplomacy.execute() would tie the
## severities to whatever the shipped verbs happen to use.
## V1.3g. A new game has no pact and no deployment, so a frame of the nation panel
## shows one "Alliance: none" caption and an em dash on the budget panel, and proves
## nothing about the rows that matter. Same argument --coerce, --orgs and --agenda
## each made; this is the fourth time.
##
## Stands up BOTH kinds of commitment, because they are the two things the panel has
## to be able to tell apart: a chosen deployment the player may end, and an obliged
## one they may not. The obliged half is produced the way the game produces it --
## somebody else's measure lands on an ally and the reconciler opens it -- rather
## than by writing the register, so the frame captures a state the game can reach.
func _stand_up_an_alliance() -> void:
	var state = _main._state
	if state == null:
		return
	var viewer: String = _main._map_view.viewer_id()

	var chosen := "DEU" if viewer != "DEU" else "ITA"
	var obliged := "ITA" if viewer != "ITA" and chosen != "ITA" else "ESP"
	var aggressor := "GBR" if viewer != "GBR" else "CHE"

	for ally in [chosen, obliged]:
		if state.nations.has(ally):
			Defence.sign_pact(state, viewer, String(ally), _PactStub.new())

	if state.nations.has(chosen):
		Defence.open_deployment(state, viewer, chosen, DefenceK.DEPLOYMENT_CHOSEN, null)
	if state.nations.has(obliged) and state.nations.has(aggressor):
		state.measures[Relations.directed_key(aggressor, obliged)] = _terms(state, "tariff", 0.6)

	# The real reconciler, so the obliged entry and both prices are the ones the
	# monthly tick would have produced.
	Defence.tick_month(state)
	Budget.recompute(state, state.player())
	_main._map_view.queue_redraw()


class _PactStub:
	var id: String = "screenshot_pact"
	var action_name: String = "Defensive Pact"


## V1.4a. Subsidises the player's largest firm through the panel's OWN command path
## -- Companies.execute() with a shipped verb -- rather than by writing the register,
## because the thing being looked at is a row the panel draws from a real result.
##
## Then runs two years of months so the share has actually moved: at the measured
## rate the firm is 90 % of the way to its endpoint at 25 months, and a frame taken
## the instant the button is pressed shows a subsidy standing against figures that
## have not answered it yet.
func _subsidise_a_firm() -> void:
	var state = _main._state
	var loader = _main._loader
	if state == null or loader == null:
		return
	var ns = state.player()

	var action = null
	for a in loader.company_actions:
		if String(a.effects.get("company", {}).get("op", "")) != "subsidise":
			continue
		if action == null or float(a.effects["company"]["intensity"]) > float(action.effects["company"]["intensity"]):
			action = a
	if action == null:
		return

	var best := ""
	var best_output := -1.0
	for company in Companies.firms_of(loader, ns.id):
		var out: float = Companies.output_eur_bn(ns, company)
		if out > best_output:
			best_output = out
			best = String(company.id)
	if best == "":
		return

	Companies.execute(state, ns, loader.company_actions, action, best, loader)
	# V1.4a's own note lived here: twenty-four ticked months were being captured under
	# a top bar still showing the starting GDP, because a hand-rolled month loop moves
	# the simulation and not the clock. _tick_months() now drives the real clock, so
	# the top bar AND the date agree with the figures -- see its header for the half
	# V1.4a's fix did not reach.
	_tick_months(24)


## V1.4b. Two rules in opposite directions on two different sectors, so the frame
## carries both captions the sector heading can draw -- a regulated industry and a
## deregulated services -- rather than one of them twice.
##
## Through Legislature.apply() rather than propose(), for the reason the balance
## harness gives: whether the chamber agrees is a different question from whether
## the panel draws the burden, and a capture flag that silently produced nothing on
## the months it did not is exactly the class of bug this tool exists to find.
## V1.5a. Passes the corruption-raising law twice, so the level is well clear of the
## rounding the panel prints, then ticks two years for the stock to travel. Through
## Legislature.apply() rather than by writing ns.corruption, so the frame is evidence
## about the channel and not only about the label.
func _corrupt_the_state() -> void:
	var state = _main._state
	var loader = _main._loader
	if state == null or loader == null:
		return
	var ns = state.player()

	for law in loader.laws:
		if float(law.effects.get("society", {}).get("corruption", 0.0)) > 0.0:
			Legislature.apply(state, ns, law, loader)
			Legislature.apply(state, ns, law, loader)

	_tick_months(24)


## V1.5b. Passes every migration-tightening law twice, then ticks four years -- longer
## than --corrupt's two, and for a reason worth stating: corruption moves the delivery
## factor the month it passes, where a migration stance moves a SHARE that then has to
## move the ratio that then has to move the stock. Three lags in series need a horizon,
## and a flag that captured a frame before the last of them had moved would be the
## measuring-the-wrong-state error this tool has now found twice.
func _tighten_migration() -> void:
	var state = _main._state
	var loader = _main._loader
	if state == null or loader == null:
		return
	var ns = state.player()

	for law in loader.laws:
		if float(law.effects.get("society", {}).get("migration", 0.0)) < 0.0:
			Legislature.apply(state, ns, law, loader)
			Legislature.apply(state, ns, law, loader)

	_tick_months(48)


## V1.5c. Cut every service the mobilised blocs care about, then run the clock until the
## unions have actually walked out.
##
## The horizon is the longest of any flag here and it has to be, for --migrate's reason
## one step further along: a grievance is a STOCK converging at UNREST_CONVERGENCE on a
## target that is itself built out of satisfactions that have to move first, so the
## chain is budget -> issue -> hardship -> stock -> threshold -> act -> card. The probe
## measures the first act under this budget at around month 36, so a flag that captured
## a frame at 24 would show a live grievance and an empty message column and prove
## nothing about the half of this session that is an agent.
func _provoke_the_unions() -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()

	# balance_probe.gd's `austerity` deltas, which is the regime the probe's own bands
	# are measured against -- so the frame shows a state the measurement describes
	# rather than one invented for the screenshot.
	var lines := {}
	for pair in [["health", -2.5], ["education", -2.0], ["defence", -1.0], ["pensions", -3.5], ["infrastructure", -2.0]]:
		lines[pair[0]] = maxf(float(ns.start_spending_pct_gdp.get(pair[0], 0.0)) + float(pair[1]), 0.0)
	Budget.commit(state, {
		"spending_pct_gdp": lines,
		"tax_rates_pct": {
			"income": float(ns.start_tax_rates_pct["income"]) + 6.0,
			"corporate": float(ns.start_tax_rates_pct["corporate"]) + 5.0,
			"vat": float(ns.start_tax_rates_pct["vat"]) + 4.0,
		},
	})

	_tick_months(48)


## R3: VAT and health up, drafted on the Finances page; "tabled" puts it before the Assembly and clears the draft.
func _stage_the_bill() -> void:
	if _economy_bill == "computing":
		return  # drafted once the forecast has landed (_process)
	if not ["drafted", "tabled", "flat", "tax", "newtax", "units"].has(_economy_bill):
		push_error("screenshot: --economy-bill '%s' is not one of drafted, tabled, flat, tax, newtax, units, computing" % _economy_bill)
		return
	var finances = _draft_the_bill()
	var ns = _main._state.player()
	if ["tabled", "newtax", "units"].has(_economy_bill):
		if not bool(FinanceBill.table(_main._state, _main._loader, finances._draft.bill()).get("tabled", false)):
			push_error("screenshot: --economy-bill: the bill did not table")
		finances._draft.revert()
		if _economy_bill == "newtax":
			ns.tabled_bill["finance"] = {FinanceBill.CREATE: {"wealth": 1.0}}
		elif _economy_bill == "units":
			ns.tabled_bill["finance"] = {"units": []}
	_main._windows.mark_all_dirty()


func _draft_the_bill():
	var finances = _main._windows.frame("finances")._content
	var ns = _main._state.player()
	var vat := 0.1 if _economy_bill == "flat" else 5.0
	finances._draft.set_value("tax_rates_pct", "vat", float(ns.tax_rates_pct["vat"]) + vat)
	if _economy_bill != "flat" and _economy_bill != "tax":
		finances._draft.set_value("spending_pct_gdp", "health", float(ns.spending_pct_gdp["health"]) + 1.5)
	return finances


## R2: the vote's date for --economy-vote. The state's own months to the vote are moved, never the clock.
func _stage_the_vote() -> void:
	var state = _main._state
	var ns = state.player()
	var at := int(state.year) * 12 + int(state.month)
	match _economy_vote:
		"beyond":
			at += 30
		"now":
			pass
		"last":
			ns.term_limit = 1
			ns.terms_served = 1
			at += 8
		"opening":
			state.history = state.history.slice(-1)
			at += 16
		_:
			push_error("screenshot: --economy-vote '%s' is not one of beyond, now, last, opening" % _economy_vote)
			return
	var month := (at - 1) % 12 + 1
	var year := (at - month) / 12
	if bool(ns.has_executive):
		ns.next_executive_year = year
		ns.next_executive_month = month
	else:
		ns.next_election_year = year
		ns.next_election_month = month
	_main._hud.ribbon.mark_dirty()  # its signature has no vote date: without this the time bar keeps the old one


## V1.6a. Ticks forward to the month France is deepest in a SLUMP, so a frame of the
## economy panel or the budget panel shows the cycle doing something.
##
## Exists for --coerce's reason: a frame of a channel sitting at its epoch zero proves
## nothing about it. And unlike every other setup flag on this list it commits NO BUDGET
## AT ALL -- the row it captures is *recessions arriving whether or not deserved*, so a
## flag that provoked one with a budget would be photographing the wrong mechanic.
##
## The trough is FOUND rather than guessed: src/sim/cycle.gd is a pure function of the
## clock, so the worst month can be read off it before the run starts. That is the same
## property the forecast band on src/ui/budget_panel.gd rests on, exercised from the
## other end.
## Run the economy hot until the price level has moved, and capture THAT. V1.6b.
##
## The flag exists for the reason --orgs and --unrest do: the readout is a DEVIATION
## against the nation's own start, so it reads exactly +0.0 on a new game and a frame
## of that proves nothing about the line, the sign or the thirteenth issue's place on
## the polling agenda.
##
## Through Budget.commit() rather than by writing ns.inflation_pct, because that field
## has exactly ONE writer and tests/test_inflation.gd fails if a second appears -- a
## tool that poked it directly would capture a state the model cannot reach. Which also
## means the frame is honest about how SMALL the reachable movement is: the probe
## measures 0.145 points, so the caption moves by a tenth and the panel has to be
## legible at that size or the line is not doing its job.
## V1.6c. Run the debt up until the bond market notices, so the economy panel's new
## caption is photographed saying something.
##
## THE MONTH COUNT IS THE WHOLE FLAG, and both directions of getting it wrong are already
## on this project's record. V1.4c's flags ticked without advancing the real clock, so
## the date read 01 JAN 2026 beside figures that had moved; V1.6b's --inflate ticked 48
## months and ran PAST the thing it exists to photograph, because the demand impulse was
## spent. Here the failure would be a frame in which the rating still reads the letter
## every game opens on, which proves the caption compiles and nothing else.
##
## 40 months is measured rather than guessed: tools/credit_probe.gd table (i) puts
## `hands_off` into BB+ at month 64 and a spendthrift budget gets there sooner, so this
## clears the opening band with room and stops well short of the spiral that would put
## the panel on a figure no player reaches.
func _lose_the_markets() -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()
	Budget.commit(state, {
		"spending_pct_gdp": {
			"health": float(ns.start_spending_pct_gdp["health"]) + 3.0,
			"pensions": float(ns.start_spending_pct_gdp["pensions"]) + 3.5,
			"infrastructure": float(ns.start_spending_pct_gdp["infrastructure"]) + 2.5,
		},
		"tax_rates_pct": {
			"income": maxf(0.0, float(ns.start_tax_rates_pct["income"]) - 6.0),
			"corporate": maxf(0.0, float(ns.start_tax_rates_pct["corporate"]) - 7.0),
		},
	})
	_tick_months(40)


## V1.6d. Both new taxes and a steeper income schedule, then eighteen months.
##
## THE MONTH COUNT IS THE THING TO GET RIGHT AND BOTH FAILURE DIRECTIONS ARE ON THIS
## PROJECT'S RECORD. V1.4c found every flag ticking without advancing the clock, so the
## date read 01 JAN 2026 beside figures that had moved; V1.6b found `--inflate` ticking
## PAST the thing it exists to photograph. Here the readout is the budget panel's
## inequality row, which responds to the commit IMMEDIATELY through the policy offset --
## the offset is a pure read, not a stock -- so a long run is not needed and would only
## let Demography's own drift muddy the figure the flag exists to show. Eighteen months
## is enough for the clock to be visibly elsewhere and short of the 2028 election.
func _soak_the_rich() -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()
	Budget.commit(state, {
		"tax_rates_pct": {
			"capital_gains": float(ns.start_tax_rates_pct["capital_gains"]) + 12.0,
			"wealth": float(ns.start_tax_rates_pct["wealth"]) + 0.8,
		},
		"tax_progressivity": TaxK.PROGRESSIVITY_BASE + 0.6,
	})
	_tick_months(18)
	# *** AND THE PANEL HAS TO BE RE-SYNCED, WHICH IS THE THIRTEENTH SCREENSHOT PASS'S
	# FIND. *** budget_panel.gd captures `_pending` in setup() and refreshes FROM it, so a
	# budget committed by anything other than its own sliders leaves the panel showing the
	# pre-commit position in the lever column AND offering it back as the "proposed"
	# column -- the first frame of this flag showed capital gains at 30.0 against a live
	# 42.0, and a proposal that would have UNDONE the budget the flag had just committed.
	#
	# This is a live bug and not only a tool one: Legislature.apply() commits tax changes
	# the same way, so a law passing while the budget window is open does exactly this.
	# Fixing it properly is a design call this session is not the place for -- what
	# happens to a player's half-finished edits when a law lands underneath them? -- so
	# the tool re-syncs and the bug is written down. See docs/tax-model.md section 11.
	if _main._windows.frame("finances") != null:
		_main._windows.frame("finances")._content.setup(_main._state, _main._loader)


func _overheat_the_economy() -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()
	Budget.commit(state, {
		"spending_pct_gdp": {
			"health": float(ns.start_spending_pct_gdp["health"]) + 2.0,
			"infrastructure": float(ns.start_spending_pct_gdp["infrastructure"]) + 1.5,
			"education": float(ns.start_spending_pct_gdp["education"]) + 1.0,
		},
		"tax_rates_pct": {
			"income": maxf(0.0, float(ns.start_tax_rates_pct["income"]) - 3.0),
			"vat": maxf(0.0, float(ns.start_tax_rates_pct["vat"]) - 2.0),
		},
	})
	# 18 months, not 48, and that is the second half of the same finding. The demand
	# impulse has a 6.6-month half-life and is spent after three years, so by month 48
	# unemployment is back at its structural rate, inflation has converged back to the
	# anchor and the frame captures a deviation of zero -- a flag that ticks PAST the
	# thing it exists to photograph. The peak is around a year and a half in.
	_tick_months(18)


func _run_into_a_recession() -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()

	var worst_month := 24
	var worst := 0.0
	for m in range(6, 120):
		var v: float = Cycle.impulse_pct(ns, state.year + int(m / 12), (m % 12) + 1)
		if v < worst:
			worst = v
			worst_month = m
	_tick_months(worst_month)


## Put the press under state oversight and run the clock far enough for the framing to
## reach a bloc row. V1.5d.
##
## Through Legislature.apply() rather than by writing ns.press_freedom, because that
## field has exactly ONE writer and a tool that poked it directly would capture a state
## the game cannot produce -- the same reason _corrupt_the_state() passes a law.
##
## Provokes first and only then censors, which is what makes the frame worth looking at:
## `emergency_broadcasting_powers` is gated on unrest_pct >= 35, so a calm France cannot
## reach it at all, and a screenshot of a law nobody can pass proves nothing about the
## panel. The regime is balance_probe.gd's `managed_then_austerity`, the one V1.5c
## established is REACHABLE -- govern well, win, then provoke.
func _muzzle_the_press() -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()

	Budget.commit(state, {
		"spending_pct_gdp": {"defence": maxf(float(ns.start_spending_pct_gdp.get("defence", 0.0)) - 1.4, 0.0)},
		"tax_rates_pct": {"vat": float(ns.start_tax_rates_pct["vat"]) + 3.0},
	})
	_tick_months(20)

	var lines := {}
	for pair in [["health", -2.5], ["education", -2.0], ["defence", -1.0], ["pensions", -3.5], ["infrastructure", -2.0]]:
		lines[pair[0]] = maxf(float(ns.start_spending_pct_gdp.get(pair[0], 0.0)) + float(pair[1]), 0.0)
	Budget.commit(state, {
		"spending_pct_gdp": lines,
		"tax_rates_pct": {
			"income": float(ns.start_tax_rates_pct["income"]) + 6.0,
			"corporate": float(ns.start_tax_rates_pct["corporate"]) + 5.0,
			"vat": float(ns.start_tax_rates_pct["vat"]) + 4.0,
		},
	})
	_tick_months(40)

	for law in _main._loader.laws:
		if law.id == "broadcasting_oversight_act":
			Legislature.apply(_main._state, ns, law, _main._loader)
			break
	_tick_months(12)


func _regulate_a_sector() -> void:
	var state = _main._state
	var loader = _main._loader
	if state == null or loader == null:
		return
	var ns = state.player()

	# Industry twice and services once, and the counts are not arbitrary. One rule
	# each way came out at "-0.000 pts unemployment" on the ledger: industry's 186k
	# named jobs at a 0.40 burden and services' 213k at a -0.35 one shed and hire
	# within fifteen people of each other, so the frame drew both sector CAPTIONS and
	# an empty jobs ROW -- a capture that proves one of the two things it exists to
	# prove. The sixth session running in which running the tool found something.
	for law_id in ["workplace_safety_act", "workplace_safety_act", "financial_deregulation"]:
		for law in loader.laws:
			if law.id == law_id:
				Legislature.apply(state, ns, law, loader)

	_tick_months(24)


## V1.4c. Nationalises the largest firm outright, takes a minority stake in a
## second one so the frame carries both a whole holding and a partial one, and then
## regulates the sector the big one sits in -- because the jobs shield is what
## ownership buys and a shield with nothing to shield against draws a zero. That is
## V1.4b's own --regulate bug applied in advance rather than found afterwards.
##
## Through Companies.execute() with shipped verbs rather than by writing the
## register, for the reason --subsidy gives: the precondition path is part of what
## the frame is meant to prove.
func _nationalise_a_firm() -> void:
	var state = _main._state
	var loader = _main._loader
	if state == null or loader == null:
		return
	var ns = state.player()

	var full = null
	var minority = null
	for a in loader.company_actions:
		if String(a.effects.get("company", {}).get("op", "")) != "nationalise":
			continue
		var stake := float(a.effects["company"]["stake"])
		if full == null or stake > float(full.effects["company"]["stake"]):
			full = a
		if minority == null or stake < float(minority.effects["company"]["stake"]):
			minority = a
	if full == null:
		return

	var ranked: Array = []
	for company in Companies.firms_of(loader, ns.id):
		ranked.append([Companies.output_eur_bn(ns, company), String(company.id), String(company.sector)])
	ranked.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	if ranked.is_empty():
		return

	# The whole holding goes on the LARGEST firm, which is the row the model's claims
	# are about -- and the minority stake goes on the largest firm of the panel's
	# FIRST sector, which is the row the frame can actually show. The first draft put
	# both on the two largest, and both are services: every visible firm read
	# "private", every visible sector heading read its plain caption, and the capture
	# proved nothing about either row it exists to draw while the live figures sat in
	# the ledger above them. The register is sorted by sector on that panel and the
	# largest firms are not in the first one -- which no amount of correct state fixes.
	var head := String(ranked[0][1])
	var head_sector := String(ranked[0][2])
	var first_sector := String(EK.SECTOR_TREND.keys()[0])
	var visible := ""
	for row in ranked:
		if String(row[2]) == first_sector:
			visible = String(row[1])
			break

	Companies.execute(state, ns, loader.company_actions, full, head, loader)
	if minority != null and minority != full and visible != "":
		Companies.execute(state, ns, loader.company_actions, minority, visible, loader)

	# The burden the shield is there to absorb, on BOTH sectors: the wholly-owned
	# firm's, because that is where the shield is total, and the visible one's,
	# because a sector caption the frame cannot reach proves nothing.
	for law in loader.laws:
		if law.theme != "business":
			continue
		var sector := String(law.effects.get("company", {}).get("sector", ""))
		if sector != head_sector and sector != first_sector:
			continue
		if float(law.effects["company"].get("burden", 0.0)) <= 0.0:
			continue
		Legislature.apply(state, ns, law, loader)

	_tick_months(24)


## V4.7b B4, for --bid. Writes the bid's three scalars exactly as
## industry.gd::_bids writes them, on the largest major an eligible foreign
## bidder would actually target (same sector, larger live share -- the machine's
## own eligibility, so the frame shows a bid the machine could have opened).
## NOT followed by _tick_months: the bid window is 3 months and the machine
## ticks it down -- a capture staged and then ticked lapses the very row it
## exists to show. The panel's block/allow row and the brass cluster mark read
## the register directly, so nothing else is needed to make them speak.
func _open_a_bid() -> void:
	var state = _main._state
	var loader = _main._loader
	if state == null or loader == null:
		return
	var ns = state.player()

	var ranked: Array = []
	for company in Companies.majors_of(loader, ns.id):
		ranked.append([Companies.share_of_company(ns, company), String(company.id), String(company.sector)])
	ranked.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	if ranked.is_empty():
		return

	for row in ranked:
		var target_id := String(row[1])
		var target_sector := String(row[2])
		var live: float = float(row[0])
		var eligible: Array = []
		for other_id: String in state.nations.keys():
			if other_id == ns.id or other_id == state.player_nation_id:
				continue
			for other in Companies.majors_of(loader, other_id):
				if other.sector != target_sector:
					continue
				if bool(state.nations[other_id].companies.get(other.id, {}).get("failed", false)):
					continue
				if Companies.share_of_company(state.nations[other_id], other) > live:
					eligible.append(other_id + "|" + other.id)
		if eligible.is_empty():
			continue
		eligible.sort()
		var entry: Dictionary = ns.companies[target_id]
		entry["bid_bidder"] = eligible[0]
		entry["bid_price_eur_bn"] = Companies.value_eur_bn(ns, _firm_by_id(loader, ns.id, target_id))
		entry["bid_months_left"] = IndustryK.BID_WINDOW_MONTHS
		return


## V4.7b B4, for --failing. Writes the failure exactly as industry.gd::_failures
## commits it -- all nine writes: `failed`, `share` 0.0 to the unnamed
## residual, the support stopped, the foreign interest dead (bid scalars AND
## the courtship), the seat vacated, and the rescue window (the pass-2 zombie fix and the pass-4 ghost-bid fix are part of the
## commit; --subsidy --failing composition stages on the same largest firm,
## so the subsidy clear is what keeps the frame a state the machine could
## produce) -- on the largest major, which is the payroll the failing-majors
## section prices most loudly. NOT followed by _tick_months for the reason
## _open_a_bid states: the window lapses, and a lapsed failure is a committed
## one whose row the panel does not draw.
func _fail_a_major() -> void:
	var state = _main._state
	var loader = _main._loader
	if state == null or loader == null:
		return
	var ns = state.player()

	var ranked: Array = []
	for company in Companies.majors_of(loader, ns.id):
		ranked.append([Companies.output_eur_bn(ns, company), String(company.id)])
	ranked.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	if ranked.is_empty():
		return
	var head := String(ranked[0][1])
	var entry: Dictionary = ns.companies.get(head, {})
	if entry.is_empty():
		return
	entry["failed"] = true
	entry["share"] = 0.0
	entry["subsidy"] = 0.0
	entry["bid_bidder"] = ""
	entry["bid_price_eur_bn"] = 0.0
	entry["bid_months_left"] = 0
	entry["courted"] = 0.0
	entry["board_chair"] = ""
	entry["rescue_months_left"] = IndustryK.RESCUE_WINDOW_MONTHS


## V4.2 close-out, for --tax. The tax rows live on the Books page since V5.3 Finances slice 2: it opens with
## the VAT row's editor open (the register is the content, and the frame checks that the row builds off it).
func _open_the_tax_code() -> void:
	_main._windows.open("finances")
	# open() silently no-ops on an unregistered id -- B14's own guard, which the
	# generic --open path carries and a direct open() call must carry too.
	if not _main._windows.is_open("finances"):
		push_error("screenshot: --tax could not open the Books page")
	else:
		_main._windows.frame("finances")._content.open_row("tax_rates_pct", "vat")
		print("--tax: the Books page is open, the VAT row's editor open")


## For --books*: the Books page in the states of slice 2 (an open row, a draft, a bill at vote, a refusal).
func _stage_the_books() -> void:
	var FinanceBill = preload("res://src/sim/finance_bill.gd")
	var ns = _main._state.player()
	if _books_autumn or _books_new_tax:
		_main._state.month = int(_main._loader.nations[ns.id].finance_autumn_month)
	_main._windows.open("finances")
	var page = _main._windows.frame("finances")._content
	page._process(0.0)
	if _books_autumn:
		page._draft.set_create("plastic_packaging_tax", 0.6)
		page._draft.toggle_abolish("sugar_drinks_levy")
		page._open_id = "tax_rates_pct:plastic_packaging_tax"
	if _books_tabled:
		FinanceBill.table(_main._state, _main._loader, {"tax_rates_pct": {"vat": 2.0}, "spending_pct_gdp": {"health": 0.5}})
	if _books_refused:
		ns.tabled_bill = {"law_id": "workplace_safety_act", "vote_year": _main._state.year, "vote_month": _main._state.month, "vote_day": 28}
	if _books_queued:
		ns.tabled_bill = {"law_id": "workplace_safety_act", "vote_year": _main._state.year, "vote_month": _main._state.month, "vote_day": 28}
		preload("res://src/sim/bill_queue.gd").add(_main._state, {"finance": {"tax_rates_pct": {"vat": 1.0}}, "force": false})
	if _books_all_taxes:
		for kind in ns.tax_library:
			if not ns.tax_rates_pct.has(kind):
				ns.tax_rates_pct[kind] = preload("res://src/ui/finance_autumn.gd").default_rate(ns, String(kind))
		for group in preload("res://src/ui/finance_rows.gd").GROUP_NAME:
			page._open_groups[group] = true
		_main._state.day += 1  # the books are read once a day
	if _books_new_tax:
		page._open_id = preload("res://src/ui/finance_list.gd").NEW_TAX
	if _books_row != "":
		page.open_row(_books_row.get_slice(":", 0), _books_row.get_slice(":", 1))
	if _books_draft or _books_refused:
		page._draft.set_value("tax_rates_pct", "income", float(ns.tax_rates_pct["income"]) + 2.0)
		# A row at vote is locked in play: an amendment never drafts it again.
		if not _books_tabled:
			page._draft.set_value("spending_pct_gdp", "health", float(ns.spending_pct_gdp["health"]) + 1.5)
		page._draft.set_value("spending_pct_gdp", "education", float(ns.spending_pct_gdp["education"]) - 0.5)
	for id: String in _books_set:
		page._draft.set_value(id.get_slice(":", 0), id.get_slice(":", 1), float(_books_set[id]))
	if _books_units:
		page._draft.set_value("tax_rates_pct", "fuel_duty", float(ns.tax_rates_pct["fuel_duty"]) + 0.05)
		page._draft.set_brackets(float(ns.tax_progressivity) + 0.1)
	if _books_move:
		# A share move drafted (Finances slice 5): the footer's "Apply the moves" (alone) or beside the rows of --books-draft.
		page._draft.add_move("health", "hospitals", "prevention", 0.02)
	if _books_sheet:
		page._draft.set_value("tax_rates_pct", "vat", float(ns.tax_rates_pct["vat"]) + 2.0)
		page._draft.set_value("spending_pct_gdp", "health", float(ns.spending_pct_gdp["health"]) + 1.5)
		page._draft.set_value("spending_pct_gdp", "education", float(ns.spending_pct_gdp["education"]) - 0.5)
	if _books_range:
		page._draft.set_value("tax_rates_pct", "vat", 80.0)
	if _books_surplus:
		page._draft.set_value("spending_pct_gdp", "pensions", float(ns.spending_pct_gdp["pensions"]) - 8.0)
	if _books_long:
		for line in ns.spending_pct_gdp:
			page._draft.set_value("spending_pct_gdp", String(line), float(ns.spending_pct_gdp[line]) + 0.5)
		for kind in ns.tax_rates_pct:
			if float(ns.tax_rates_pct[kind]) > 0.0:
				page._draft.set_value("tax_rates_pct", String(kind), float(ns.tax_rates_pct[kind]) + 0.1)
	page._stamp = ""
	page._dirty = true
	page._process(0.0)
	page._forecast.drain()
	page._process(0.0)
	if _books_sheet or _books_document:
		page._open_sheet()
		page._sheet.refresh()
		var force: CheckBox = page._sheet.find_child("Force", true, false)
		if _books_force and force != null:
			force.button_pressed = true
		elif _books_force:
			push_error("screenshot: --books-force found no force box (the draft is refused, or no forced passage)")
	if _books_unfold:
		var folds: Array = _main.find_children("FoldRow", "BaseButton", true, false).filter(
			func(b) -> bool: return b.visible and not b.is_queued_for_deletion())
		for fold in folds:
			fold.pressed.emit()
		if folds.is_empty():
			push_error("screenshot: --books-unfold found no row of small changes")
	print("--books: row '%s', draft %s, tabled %s, refused %s" % [_books_row, _books_draft, _books_tabled, _books_refused])


## --books-ring: the keyboard on the balance chart's folded row, or on the first remove mark when there is none.
func _ring_a_link() -> void:
	var page = _main._windows.content("finances")
	var host: Node = page._sheet if _books_sheet or _books_document else _main  # the rail is not under the page
	var links: Array = host.find_children("*", "BaseButton", true, false).filter(
		func(b) -> bool: return b.is_visible_in_tree() and not b.is_queued_for_deletion())
	var found: Array = links.filter(func(b) -> bool: return b.name == &"FoldRow") + links.filter(
		func(b) -> bool: return b.has_meta("drop"))
	if found.is_empty():
		push_error("screenshot: --books-ring found no fold or remove mark to focus")
	else:
		found[0].grab_focus()


## For --moved: health up a point and a half, education down half a point,
## income up two, VAT down one -- each through its slider, so the panels hear the
## edit the way a drag sends it.
func _stage_a_buyer_walked() -> void:
	var state = _main._state
	var now: int = state.year * 12 + state.month
	for entry in state.player().companies.values():
		var row: Dictionary = entry.get("closure", {})
		if not row.is_empty():
			row["countered"] = 0.15
			# Both as Closures.answer() writes them on a countered row: the query reads them.
			row["sweetener_eur_bn"] = 0.06
			row["back_sweetener_eur_bn"] = 0.07
			row["status"] = "closed"
			row["ended"] = now
			row["negotiation"] = {"answer": "negotiate_15", "outcome": "walked", "month": now}
	_main._companies_panel.mark_dirty()


func _stage_a_buyer_back() -> void:
	var closures = preload("res://src/sim/closures.gd")
	var state = _main._state
	var ns = state.player()
	for entry in ns.companies.values():
		var row: Dictionary = entry.get("closure", {})
		if String(row.get("status", "")) == closures.ANNOUNCED:
			for a in closures.answers(state, ns, _main._loader, String(row["id"])):
				if String(a["kind"]) == "buyer":
					row["back_sweetener_eur_bn"] = float(a["sweetener_eur_bn"])
			var now: int = state.year * 12 + state.month
			row["status"] = closures.OFFERED
			row["offered"] = now
			row["due"] = now + 1
	_main._companies_panel.mark_dirty()


func _stage_a_walk() -> void:
	var processes = preload("res://src/sim/processes.gd")
	var state = _main._state
	var ns = state.player()
	var major = Companies.majors_of(_main._loader, ns.id)[0]
	for action in _main._loader.company_actions:
		if String(action.id) == "minority_stake":
			processes.start(state, ns, _main._loader, action, String(major.id))
	var row: Dictionary = ns.processes[-1]
	row["status"] = "walked"
	row["closed"] = state.year * 12 + state.month
	_main._companies_panel.mark_dirty()
	if _bill_refused:
		preload("res://src/sim/legislature.gd").apply_effects(state, ns,
			{"company_ownership": {"company_id": String(major.id), "action_id": "full_nationalisation"}}, _main._loader, "laws")
		preload("res://src/ui/proposal_note.gd").card_ownership_refusal(_main)


func _stage_a_people_pick() -> void:
	var panel = _main._people_panel
	if _people_pick == "vacant":
		preload("res://src/sim/cabinet.gd").vacate(_main._state, "health")
		panel._pick("office", "health")
		return
	var rows: Array = preload("res://src/ui/roster_rows.gd").rows(_main._state, _main._loader, _people_chip if _people_chip != "" else "needs", "")
	if rows.is_empty():
		push_error("screenshot: --people-pick first found nobody who needs you (add --request)")
		return
	panel._pick("person", String(rows[0]["id"]))
	if _people_pick == "hover":
		_hover_the_pick(String(rows[0]["id"]))


## The roster rebuilds a frame on; then the pointer "rests" on the line: the panel's own
## hover path (the card takes the pointer's column, the OS cursor's in a windowed run).
func _hover_the_pick(person_id: String) -> void:
	for i in 3:
		await process_frame
	var panel = _main._people_panel
	for node in panel._body.find_children("*", "Button", true, false):
		if node.has_meta("line") and String(node.get_meta("line")) == person_id:
			panel._show_card(person_id, node)
			return


func _stage_the_bill_at_vote() -> void:
	var region := String(_main._loader.regions[_main._state.player().id][0].id)
	FinanceBill.table(_main._state, _main._loader, {"tax_rates_pct": {"vat": 1.0, "corporate": -1.5}, "spending_pct_gdp": {"defence": 0.4},
		"programmes": {"industry": "industrial_renewal"}, "units": [{"type": "hospital", "op": "build", "rows": [{"region": region, "units": 2}]}]},
		_books_at_vote == "forced")
	if _main._state.player().tabled_bill.is_empty():
		push_error("screenshot: --books-at-vote tabled nothing")
	_main._windows.mark_all_dirty()
	if _books_at_vote == "legislature":
		_main._windows.open("legislature")
		_main._law_panel.finance_bill_opened.emit()
	else:
		_main._windows.open("finances")
		_main._windows.content("finances").go_requested.emit("legislature")


func _stage_the_region_sites() -> void:
	var ns = _main._state.player()
	var panel = _main._windows.content("region")
	var region = _main._loader.regions[ns.id][2]
	for source in _main._loader.energy_sources.keys().slice(0, 2):
		ns.plants["%s#1" % source] = {"source_id": source, "region_id": String(region.id), "lon": region.cities[0].lonlat.x, "lat": region.cities[0].lonlat.y}
	panel.open_region(String(region.id))
	await create_timer(0.5).timeout
	var row: Control = panel._body.find_children("Site_*", "Container", true, false)[0]
	var scroll := row.get_parent() as Control
	while scroll != null and not scroll is ScrollContainer:
		scroll = scroll.get_parent() as Control
	if scroll != null:
		(scroll as ScrollContainer).ensure_control_visible(row)


func _stage_the_region_sheet() -> void:
	var state = _main._state
	var ns = state.player()
	var regions: Array = _main._loader.regions.get(ns.id, [])
	var access: Dictionary = Regions.accessibility_for(ns, regions, state.region_graph)
	var panel = _main._windows.content("region")
	panel._game.open_region = String(panel.worst_first(state, ns, regions, access)[0].id)
	panel._game.measure = _region_sheet
	var NeedLens = preload("res://src/ui/need_lens.gd")
	if NeedLens.is_lens(_region_sheet):
		var banded: Array = preload("res://src/sim/units.gd").band(ns, _main._loader, NeedLens.type_of(_region_sheet)).keys()
		if not banded.is_empty():
			panel._game.open_region = String(banded[0])
		if _lens_building and not banded.is_empty():
			ns.unit_programmes.append({"id": "shot:1", "type": NeedLens.type_of(_region_sheet), "state": "building",
				"rows": [{"region": String(banded[0]), "units": 1}], "voted": preload("res://src/sim/unit_price.gd").now(state),
				"months_left": 30, "build_months": 48})
		if _lens_warning and not banded.is_empty():
			var type_id: String = NeedLens.type_of(_region_sheet)
			var units = preload("res://src/sim/units.gd")
			var shown: Dictionary = units.preview(ns, _main._loader, type_id, {})
			preload("res://src/ui/register_warning.gd").arrive(_main, {"units": [{"kind": preload("res://src/sim/unit_warnings.gd").KIND,
				"type": type_id, "region": String(banded[0]), "figure": float(shown.get(String(banded[0]), 0.0)),
				"national": units.national_figure(ns, _main._loader, type_id)}]})
	panel.mark_dirty()


func _stage_a_fund() -> void:
	var funds = preload("res://src/sim/region_funds.gd")
	var state = _main._state
	var ns = state.player()
	var loader = _main._loader
	var named: Array = []
	for region in loader.regions.get(ns.id, []):
		if preload("res://src/sim/regions.gd").output_eur_bn(ns, region.id) > 0.0:
			named.append(region)
	var low: float = float(funds.limits(loader)["share_pct"][0])
	for i in ([1, 2, 3] if _fund_cap else [1]):
		funds.start(state, ns, loader, named[i].id, low, 2)
	var panel = _main._windows.content("region")
	panel._game.open_region = String(named[1 if _fund_running else 0].id)
	# A held slot: the worst region, at the list's head, so the greyed Go and its reason are in the frame.
	if _queue != "" and not _fund_running:
		panel._game.open_region = String(panel.worst_first(state, ns, loader.regions.get(ns.id, []),
			Regions.accessibility_for(ns, loader.regions.get(ns.id, []), state.region_graph))[0].id)
	panel.mark_dirty()


## No row ships a size yet (Content tags them): the first budget bill stands in, at forty.
func _stage_the_law_verbs() -> void:
	var state = _main._state
	var ns = state.player()
	var panel = _main._law_panel
	var list = panel._laws
	var laws: Array = preload("res://src/sim/legislature.gd").available(ns, _main._loader.laws).filter(func(law) -> bool:
		return not (law.effects.get("spending_pct_gdp", {}) as Dictionary).is_empty())
	var law = laws[0]
	law.magnitude = {"value": 40.0, "reference": 40.0, "unit": "lycees"}
	list._game = state
	list._selected = String(law.id)
	list.grades[String(law.id)] = 10.0
	if _law_verbs == "grade-tabled":
		preload("res://src/sim/legislature.gd").propose(state, _main._loader, law, false, false, 10.0)
	elif _law_verbs != "grade":
		preload("res://src/ui/law_address.gd").give(list, law)
	if _law_verbs == "address-again":
		state.day += 1
		list._selected = String(laws[1].id)
		list.address_open = list._selected
	panel.mark_dirty()


## The order paper: the first open ordinary law tabled, two (or three) queued behind it, the next
## one's sheet selected. "queue-menu" opens the first queued place's plate.
func _stage_the_queue() -> void:
	var state = _main._state
	var ns = state.player()
	var panel = _main._law_panel
	var ids: Array = []
	for law in preload("res://src/sim/legislature.gd").available(ns, preload("res://src/sim/bills.gd").open(state, ns, _main._loader)):
		if not law.constitutional:
			ids.append(String(law.id))
		if ids.size() == 5:
			break
	var first = preload("res://src/sim/legislature.gd").open_law(state, ns, _main._loader, ids[0])
	preload("res://src/sim/legislature.gd").propose(state, _main._loader, first)
	for i in (3 if _queue == "queue-full" else 2):
		preload("res://src/sim/bill_queue.gd").add(state, {"law_id": ids[i + 1]})
	panel._laws.select(ids[4])
	panel.mark_dirty()


## "queue-menu": a few frames after the tab has refreshed, so the paper it opens from exists: the right click
## docks the place's verbs under the paper (the rework pass's C, no plate).
func _open_the_queue_menu() -> void:
	_main._law_panel._paper.places[1].menu_requested.emit(0)


## Bought today and out; or, with its day forced to today, printed and carded by the poll's
## own road. The briefing stands open on it, or the address's strip reads it.
func _stage_a_poll() -> void:
	var polls = preload("res://src/sim/measure_polls.gd")
	var state = _main._state
	var panel = _main._law_panel
	var law = preload("res://src/sim/legislature.gd").available(state.player(), _main._loader.laws)[0]
	polls.commission(state, _main._loader, String(law.id), "standard")
	polls.commission(state, _main._loader, String(law.id), "quick")
	if _poll != "poll":
		polls.bought(state.player(), String(law.id))["quick"]["due_day"] = preload("res://src/sim/calendar.gd").day_number(int(state.year), int(state.month), int(state.day))
		for row in polls.deliver_due(state, int(state.day)):
			preload("res://src/ui/poll_card.gd").arrived(_main, row)
	if _poll == "poll-address":
		panel._laws.address_open = String(law.id)
		panel._laws.select(String(law.id))
		panel.mark_dirty()
	else:
		panel.brief_requested.emit(law)


func _stage_the_industry_tab() -> void:
	var processes = preload("res://src/sim/processes.gd")
	var state = _main._state
	var ns = state.player()
	var loader = _main._loader
	var majors: Array = Companies.majors_of(loader, ns.id)
	var panel = _main._companies_panel
	for action in loader.company_actions:
		if String(action.id) == "minority_stake" and majors.size() > 1:
			processes.start(state, ns, loader, action, String(majors[1].id))
			# An ask posts in its stage's last month: the row reads "1 month left".
			for row in ns.processes:
				row["months_left"] = 1
				preload("res://src/sim/process_asks.gd").post(ns, row, action, state.year * 12 + state.month, majors[1])
	# G3 S3: a firm's verbs are its sector tab's firm sheet (the overview's card is gone): the
	# first major picked there, a live verb focused, for a frame of that tab.
	var tab = _main._sector_panels[String(majors[0].sector)]
	tab._select(String(majors[0].id))
	for action in Companies.available(state, ns, loader.company_actions, String(majors[0].id), loader):
		if preload("res://src/ui/company_verb.gd").refusal(state, loader, ns, majors[0], action) == "":
			tab._focus_verb = String(action.id)
			break
	panel.mark_dirty()


func _move_the_levers() -> void:
	var ns = _main._state.player()
	var page = _main._windows.frame("finances")._content
	page._draft.set_value("spending_pct_gdp", "health", float(ns.spending_pct_gdp["health"]) + 1.5)
	page._draft.set_value("spending_pct_gdp", "education", float(ns.spending_pct_gdp["education"]) - 0.5)
	page._draft.set_value("tax_rates_pct", "income", float(ns.tax_rates_pct["income"]) + 2.0)
	page._draft.set_value("tax_rates_pct", "vat", float(ns.tax_rates_pct["vat"]) - 1.0)
	page._paint(ns)
	page._forecast.drain()
	page._paint(ns)
	print("--moved: health +1.5, education -0.5 (Budget tab), income +2, vat -1 (Books page draft), uncommitted")


## V4.2 close-out, for --compose. The draft goes through Statute.draft()
## itself -- the machine validates, prices and parks it, so a refusal here is
## a spec bug and is made unmissable rather than photographed over -- and the
## briefing opens over the parked draft through main.gd's own handler body,
## the exact two lines the tax panel's compose flow runs (the briefing is
## main-owned; this is its one open_for_draft caller in the game). The
## legislature window is open behind it because the briefing is the only
## surface a parked draft renders on and the frame should carry the chamber
## the bill is parked FOR. NOT ticked: months_left positive is the claim.
func _draft_a_bill() -> void:
	var state = _main._state
	var loader = _main._loader
	if state == null or loader == null:
		return
	var ns = state.player()

	# A moderate two-channel bill: an income rise buys a health rise. Sized
	# well under the drafting ceiling (0.675 of 6.0, so 3 months parked) and
	# priced across four blocs, which is what the briefing's price section
	# exists to show; the position is a centrist one so the bill itself makes
	# no statement the channels have not already made.
	var spec := {
		"name": "The Health and Work Act",
		"position": {"economic": 0.2, "social": 0.0},
		"channels": {
			"tax_rates_pct": {"income": 3.0},
			"spending_pct_gdp": {"health": 0.3},
		},
	}
	var result: Dictionary = Statute.draft(state, ns, loader, spec)
	if not bool(result.get("ok", false)):
		printerr("--compose: the draft was refused: %s" % String(result.get("refusal", "")))
		return

	_main._windows.open("legislature")
	_main._briefing.open_for_draft(
		ns.draft_bills[String(result["draft_id"])], String(result["draft_id"]), state, loader)
	_main._briefing.show()
	print("--compose: %s parked, size %.3f, %d months left, briefing visible: %s" % [
		String(result["draft_id"]), float(result["size"]), int(result["months"]),
		_main._briefing.visible])


## V4.2 close-out, for --pmb. The chiefs' lobby bill, every write a write the
## machine makes -- the same discipline test_industry's forced mechanics use:
##
## The lobby only fires above the burden floor, so the burden stands first --
## through the ONE applier, --regulate's own move, and the clock never moves,
## so the staged month is the frame's month and the pair (burden 0.4, easing
## law in the pool) is a state the machine reaches on an ordinary Tuesday.
func _lobby_a_bill() -> void:
	var state = _main._state
	var loader = _main._loader
	if state == null or loader == null:
		return
	var ns = state.player()

	var burden = null
	for law in loader.laws:
		if String(law.id) == "workplace_safety_act":
			burden = law
	if burden == null:
		printerr("--pmb: workplace_safety_act did not load")
		return
	Legislature.apply(state, ns, burden, loader)

	# _lobby()'s own body, minus only the hazard draw: the sector, then that
	# sector's biggest major, then the easing law the candidate pool holds,
	# into the same _table_bill() call _lobby() makes with the chief signed
	# on. The month is the machine's own absolute-month index, so the sponsor
	# draw inside the easing-law pick keys the same Cycle hash a real table
	# would.
	var sector: String = Statute._burdened_sector(ns)
	if sector == "":
		printerr("--pmb: no sector stands above the lobby floor after the burden")
		return
	var firm = Statute._biggest_major(ns, loader, sector)
	if firm == null:
		printerr("--pmb: %s has no %s major with a chief to sign the ask" % [ns.id, sector])
		return
	var month: int = Statute._abs_month(state)
	var law = Statute._burden_easing_law(ns, loader, sector, month)
	if law == null:
		# The machine's own fall-through: a fired lobby with no easing law to
		# name tables a plain backbench bill -- the same row the panel draws,
		# minus the backer line.
		Statute._table_bill(ns, loader, month)
	else:
		Statute._table_bill(ns, loader, month, String(firm.id), String(firm.chief_id), law)
	# Both staging paths converge here, and the WINDOW opens after the stage
	# (the compose stage's order): the panel's ASSEMBLY BILLS section is the
	# frame's subject, and a window opened before its state existed would
	# refresh empty and only the next dirty-mark would fill it.
	_main._windows.open("legislature")
	# The row's own three reads, printed the way the panel will resolve them:
	# a chief the loader cannot name would fall back to "the chief" on the
	# frame, and that is a console fact before it is a pixel one.
	var entry: Dictionary = ns.assembly_bills.values()[ns.assembly_bills.size() - 1]
	print("--pmb: %s tabled, %d months left, backer %s (%s), chief %s" % [
		String(entry["law_id"]), int(entry["months_left"]),
		loader.firm_name(ns.id, String(entry["backer_firm"])),
		String(entry["backer_firm"]),
		loader.person_name(String(entry["backer_chief"]))])


## The one firm lookup the two stages above need, and deliberately not a
## general helper: a capture flag that reaches firms by id is one flag, not
## an API.
func _firm_by_id(loader, nation_id: String, firm_id: String):
	for company in Companies.firms_of(loader, nation_id):
		if company.id == firm_id:
			return company
	return null


## Runs the world forward N months through the REAL clock, and the fifth flag to
## need this is the one that found why that matters.
##
## Every flag before this one hand-rolled the loop and called main.gd's
## `_on_month_elapsed()` directly, which advances the simulation and leaves the
## Clock node where it was -- so `clock_cluster.refresh(_clock)` had nothing new to
## draw and every frame with a tick loop behind it was captured under a date reading
## 01 JAN 2026. V1.4a found the same disagreement one row up, on the top bar, and
## fixed it with `_update_top_bar()`; the date underneath it stayed wrong, and
## `--agenda`, `--book`, `--subsidy` and `--regulate` have all been shipping frames
## that disagree with themselves since.
##
## Driving `advance_one_day()` fixes it at the source rather than by refreshing a
## second widget: main.gd connects both clock signals in `_ready()`, so this is the
## path a played game takes, day resolution and all. U6a's dispatch runs here too,
## which no hand-rolled month loop ever exercised.
## --clock-mark: the clock as each state leaves it. The new game's own offer is the programme's hold; the others
## set it aside first. The date stays put (no day passes) so a running clock frames the same twice.
func _stage_clock_mark() -> void:
	# The opening day books an audience on the capture's first tick: it is another frame (--audience).
	load("res://src/ui/audience_driver.gd").scene_of(_main).visiting = ""
	_main._windows.close("audience")
	_main._holds.release("audience")
	if _clock_mark != "programme":
		_main._holds.stop()
	if _clock_mark == "running":
		_main._holds.by_hand()
		_main._holds.pick_speed(2)
		_main._clock.set_process(false)
	elif _clock_mark == "decision":
		var ev = load("res://src/sim/events.gd").event_by_id(_main._loader, "for_neighbour_checks")
		var entry := {"event_id": String(ev.id), "event_name": ev.event_name, "months_left": 4, "severity": 1,
			"category": ev.category, "interrupt": false, "speaker": ""}
		_main._state.player().event_queue.append(entry)
		load("res://src/ui/desk_cards.gd").push(_main, ev, entry)
		_main._unseen_events[String(ev.id)] = true
		_main._hold_for_decision()
	_main._hud.clock_cluster.refresh(_main._clock, load("res://src/ui/hold_reason.gd").line(_main))


## --file event: the wheat-failure decision on the desk and its docked page; --file request (with --request):
## the first request's page.
func _stage_a_file() -> void:
	var Files := load("res://src/ui/files_driver.gd")
	var InboxFiles := load("res://src/ui/inbox_files.gd")
	var staged: String = {"event": "com_wheat_failure", "crossing": "for_neighbour_checks", "decided": "for_neighbour_checks"}.get(_file, "")
	if staged != "":
		var ns = _main._state.player()
		var ev = load("res://src/sim/events.gd").event_by_id(_main._loader, staged)
		var entry := {"event_id": String(ev.id), "event_name": ev.event_name, "months_left": 4, "severity": 1,
			"category": ev.category, "interrupt": false, "speaker": "FRA_chief_grainval" if _file == "event" else
			load("res://src/sim/speakers.gd").resolve(_main._state, ns, _main._loader, ev, 0)}
		ns.event_queue.append(entry)
		load("res://src/ui/desk_cards.gd").push(_main, ev, entry)
	for file in InboxFiles.list(_main._hud.inbox):
		var id := String(file["id"])
		if (String(_main._event_cards.get(id, "")) == staged) if staged != "" else not _main._event_cards.has(id):
			Files.activated(_main, String(file["id"]))
			if _file == "decided":
				# Through the page's own button: the answered page is drawn from what the press saw.
				var view = Files.view_of(_main)
				view._rebuild()
				var answers: Array = view.find_children("*", "Button", true, false).filter(func(b: Button) -> bool:
					return b.custom_minimum_size.x == load("res://src/ui/file_view.gd").BUTTON_WIDTH)
				answers[1].pressed.emit()
			return
	printerr("--file %s: no such file on the desk" % _file)


## --bill-fell: the coalition's seats gone for one close, so a finance bill carrying a programme, two funds and
## hospitals in three regions is voted down. --bill-withdrawn: the same bill taken back by the footer's button.
## --bill-unqueued: the same bill queued, then taken out of the queue from the order paper.
func _stage_a_fallen_bill() -> void:
	var state = _main._state
	var ns = state.player()
	var FinanceBill := load("res://src/sim/finance_bill.gd")
	var action = load("res://src/sim/investment.gd").available(state, ns, _main._loader.investment_actions)[0]
	var regions: Array = _main._loader.regions[ns.id]
	var limits: Dictionary = load("res://src/sim/region_funds.gd").limits(_main._loader)
	var funds: Array = []
	for i in 2:
		funds.append({"region_id": String(regions[i].id), "share_pct": float(limits["share_pct"][0]), "years": int(limits["years"][0])})
	var bill := {"spending_pct_gdp": {"infrastructure": 0.4},
		"programmes": {String(action.effects["investment"]["sector"]): String(action.id)}, "funds": {"start": funds},
		"units": [{"type": "hospital", "op": "build", "rows": range(3).map(
			func(i: int) -> Dictionary: return {"region": String(regions[i].id), "units": 1})}]}
	if _bill_unqueued:
		load("res://src/sim/bill_queue.gd").add(state, {"finance": bill})
		_main._windows.open("legislature")
		_main._law_panel._process(0.0)
		_main._law_panel._paper._take_out("finance")
		return
	var tabling: Dictionary = FinanceBill.table(state, _main._loader, bill, false)
	if not bool(tabling.get("tabled", false)):
		printerr("--bill-fell: not tabled: %s" % tabling)
		return
	if _bill_withdrawn:
		_main._windows.open("finances")
		_main._windows.frame("finances")._content._on_withdraw()
		return
	var seats: Dictionary = ns.seats_by_party.duplicate()
	for party in seats:
		if ns.coalition_party_ids.has(party):
			ns.seats_by_party[party] = 0
	_tick_months(1)
	_main._state.player().seats_by_party = seats
	_main._windows.mark_all_dirty()


func _stage_requests() -> void:
	var Audiences := load("res://src/sim/audiences.gd")
	var Driver := load("res://src/ui/audience_driver.gd")
	var ns = _main._state.player()
	var now: int = int(_main._state.year) * 12 + int(_main._state.month)
	var asked := 0
	var people: Array = _main._loader.people.get(String(ns.id), []).duplicate()
	if _audience_step == "m-yes":
		# The affair's yes needs a spark (a seeded draw per pair): the first person with a want and one asks.
		var Sh := load("res://src/sim/shadows.gd")
		people.sort_custom(func(a, b) -> bool: return Sh.spark(ns, String(a.id)) and not Sh.spark(ns, String(b.id)))
	for person in people:
		if not person.wants.is_empty() and asked < 2 and String(person.id) != String(ns.head_of_state_person_id) \
				and not _staged_want(person).is_empty():
			Audiences._arrive(ns, person, _staged_want(person), now, [])
			asked += 1
			if _broken_word:
				ns.exposure_evidence.append({"kind": "favour", "person_id": String(person.id), "size": 1.0,
					"month": now - 1, "leader_id": String(ns.head_of_state_person_id if ns.has_executive else ns.pm_person_id)})
	if _summon:
		for person in people:
			var pid := String(person.id)
			if not Audiences.summon_refusal(_main._state, ns, _main._loader, pid).is_empty():
				continue
			for d in Audiences.summon_days(_main._state, pid):
				if bool(d["free"]):
					Audiences.summon(_main._state, ns, _main._loader, pid, d)
					break
			break
	Driver.refresh(_main)
	var first: Dictionary = Audiences.pending(ns)[0] if not Audiences.pending(ns).is_empty() else {}
	if first.is_empty() or _request == "--request":
		return
	if _audience_step.begins_with("m-") and _audience_step != "m-yes":
		# The first request comes with money (the rare draw, staged): the currency its kind is offered.
		var kind := String(_main._loader.person_by_id[String(first["person_id"])].kind)
		var currencies: Array = load("res://src/sim/shadow_constants.gd").OFFER_KINDS.get(kind, ["party_money"])
		for row in ns.audience_requests:  # the live row: request() hands back a copy
			if String(row.get("id", "")) == String(first["id"]):
				row["offer"] = {"currency": String(currencies[0]), "amount_eur_m": 1.0}
	Driver._open_booking(_main, String(first["id"]))
	if _diary_booked:
		var grid = _main._calendar_panel._grid
		var booked := false
		var this_month := int(_main._state.year) * 12 + int(_main._state.month)
		for date in Audiences.offered_dates(_main._state, ns, String(first["id"])):
			# A later month counts whatever its day: a day number alone booked nothing from the 27th.
			if bool(date["free"]) and (int(date["year"]) * 12 + int(date["month"]) > this_month or int(date["day"]) >= int(_main._state.day) + 4):
				grid.show_month(int(date["year"]), int(date["month"]))
				grid._on_day(int(date["day"]))
				booked = true
				if _diary_busy:
					for portfolio in ["interior", "finance"]:
						_main._state.appointments.append(Calendar.make_entry(CalendarK.KIND_RESHUFFLE, int(date["year"]), int(date["month"]), int(date["day"]), "", "", "", portfolio, ""))
					_main._calendar_panel._refresh()
					grid.show_month(int(date["year"]), int(date["month"]))
				break
		if not booked:
			push_error("screenshot: --diary-booked found no free day to book; the frame shows no fresh booking")
	if _request != "--audience":
		return
	_book_and_open(String(first["id"]))


## A request booked on its first free day and that day run: the audience opens on it.
func _book_and_open(request_id: String) -> void:
	var Audiences := load("res://src/sim/audiences.gd")
	var ns = _main._state.player()
	for date in Audiences.offered_dates(_main._state, ns, request_id):
		if bool(date["free"]):
			Audiences.book(_main._state, ns, _main._loader, request_id, date)
			# The booked day through the day's own door, its month set as the
			# month handler sets it: Levers.open() refuses a day still ahead.
			_main._state.year = int(date["year"])
			_main._state.month = int(date["month"])
			_main._clock.year = int(date["year"])
			_main._clock.month = int(date["month"])
			_main._on_day_advanced(int(date["year"]), int(date["month"]), int(date["day"]))
			break


## talk-again: the first talk audience ended (at the staging), the second request booked and
## opened, so the frame is a talk band with no goodbye of the last visitor above it (#463 Design T1).
func _open_a_second_talk() -> void:
	var pending: Array = load("res://src/sim/audiences.gd").pending(_main._state.player())
	if pending.is_empty():
		push_error("screenshot: --audience-step talk-again found no second request to open")
		return
	_book_and_open(String(pending[0]["id"]))


## The want a staged request arrives on. Call 2 B (#463): a word only on an act, so every step that
## shows the cards or the money stages the person's first act want Grant can pay (a post the
## coalition cannot give greys Grant, and the struck frames then showed the question); the talk
## steps stage their first want no act answers. A person with neither is passed over ({}).
func _staged_want(person) -> Dictionary:
	var talk := _audience_step in ["talk-only", "talk-again"]
	var ns = _main._state.player()
	for want in person.wants:
		if load("res://src/sim/want_terms.gd").is_act(String(want["object"])) == talk:
			continue
		var row: Dictionary = (want as Dictionary).duplicate()
		row["person_id"] = String(person.id)
		if talk or String(load("res://src/sim/deal.gd").ask_of(_main._state, ns, _main._loader, row).get("why_not", "")) == "":
			return want
	return {}


func _stage_audience_step() -> void:
	var scene = load("res://src/ui/audience_driver.gd").scene_of(_main)
	match _audience_step:
		"grant", "talk":
			scene.cards.find_child("GrantButton", true, false).pressed.emit()
		"talk-again":
			scene._end.pressed.emit()
		"refused":
			scene.cards.find_child("RefuseButton", true, false).pressed.emit()
		"countered":
			scene.cards.find_child("CounterButton", true, false).pressed.emit()
		"m-left":
			scene.money_answered.emit(false)
		"m-taken":
			scene.money_answered.emit(true)
		"m-affair", "m-no", "m-end":
			_stage_the_affair(scene)
		"m-yes":
			# A spouse for the president and some warmth, the deal struck; the Flirt and the ask follow.
			var ns = _main._state.player()
			var leader = _main._loader.person_by_id[load("res://src/sim/president.gd").leader_id(ns)]
			if String(leader.spouse_id) == "":
				leader.spouse_id = "FRA_a_spouse_the_staging_lends"
			var pid := String(scene._view.get("person_id", ""))
			load("res://src/sim/president.gd").adjust_rapport(_main._state, ns, _main._loader, pid, 0.6)
			scene.cards.find_child("GrantButton", true, false).pressed.emit()
		"answered":
			# Someone known well: the president has met them, so the talk has more to offer.
			var pid := String(scene._view.get("person_id", ""))
			_main._state.player().person_knowledge[pid] = 1.0
			scene.cards.find_child("GrantButton", true, false).pressed.emit()
		"save":
			_main._hud.title_bar.save_load_requested.emit()


## A second person promised something due next month, through the sim's writer,
## and that month run through main's own handler: the Diary then shows a verdict
## beside the promise still in flight.
func _stage_a_verdict() -> void:
	var state = _main._state
	var ns = state.player()
	var next: int = int(state.year) * 12 + int(state.month) + 1
	for person in _main._loader.people.get(String(ns.id), []):
		if person.wants.is_empty() or String(person.id) == String(ns.head_of_state_person_id):
			continue
		if load("res://src/sim/president.gd").commit(state, ns, _main._loader, "promise", String(person.id), String(person.wants[0]["object"]), next):
			break
	var year := floori((next - 1) / 12.0)
	_main._on_month_elapsed(year, next - year * 12)


func _stage_phone() -> void:
	var Phone := load("res://src/ui/phone_driver.gd")
	var talks := load("res://src/ui/audience_talks.gd")
	var ns = _main._state.player()
	var asker := String(load("res://src/sim/audiences.gd").pending(ns)[0]["person_id"])
	var pid := asker if _phone != "people" else String(ns.pm_person_id)
	# "spent": the month's call to the asker made, so the card's Call is refused.
	if _phone == "spent":
		ns.phone_calls[pid] = int(_main._state.year) * 12 + int(_main._state.month)
		load("res://src/ui/audience_driver.gd").refresh(_main)
		return
	Phone.open_call(_main, pid, talks.gossip_people(_main, pid))
	if _phone == "dialed":
		Phone.dialog_of(_main).verbs.topic_button("family").pressed.emit()


## The money taken, a Flirt marked said on the session (its gates are the talk menu's own), the
## scene redrawn from the sim; "m-end" makes them lovers first, "m-no" asks at the next staged frame.
func _stage_the_affair(scene) -> void:
	scene.money_answered.emit(true)
	var driver := load("res://src/ui/audience_driver.gd")
	var game: Dictionary = driver._games[_main.get_instance_id()]
	(game["session"]["used_topics"] as Array).append("flirt")
	if _audience_step == "m-end":
		var ns = _main._state.player()
		load("res://src/sim/president.gd").set_bond(_main._state, ns, _main._loader, String(game["session"]["person_id"]), "affair")
	scene.show_result("", load("res://src/ui/audience_talks.gd").view_of(_main, game), "", {}, "")


## The Flirt marked said on the session and the scene redrawn from the sim, so the ask is on the screen.
func _flirt_said_and_redrawn() -> void:
	var driver := load("res://src/ui/audience_driver.gd")
	var game: Dictionary = driver._games[_main.get_instance_id()]
	(game["session"]["used_topics"] as Array).append("flirt")
	driver.scene_of(_main).show_result("", load("res://src/ui/audience_talks.gd").view_of(_main, game), "", {}, "")


func _open_audience_pick() -> void:
	var scene = load("res://src/ui/audience_driver.gd").scene_of(_main)
	if _audience_step in ["m-no", "m-yes"]:
		var ask: Node = scene.talk.find_child("Line_affair_ask", true, false)  # m-no and m-yes press it
		if ask != null:
			for button in ask.find_children("*", "Button", true, false):
				button.pressed.emit()
				break
	elif _audience_step == "counter":
		scene.cards.date_pick.pressed.emit()
	elif _audience_step == "answered":
		var first: Array = scene.talk.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return not b.disabled)
		if not first.is_empty():
			first[0].pressed.emit()


func _tick_months(months: int) -> void:
	if _main == null or _main._clock == null:
		return
	# Absolute month index rather than a (year, month) pair, so the loop cannot walk
	# past its target on a December rollover and run for a further eleven months.
	var target: int = _main._clock.year * 12 + _main._clock.month + months
	while _main._clock.year * 12 + _main._clock.month < target:
		_main._clock.advance_one_day()

	# Two years of the real clock cross a real election, and main.gd answers one by
	# opening the result screen over everything and pausing -- so the first frame
	# captured through this helper was a modal on top of the panel the flag had just
	# set up. The hand-rolled loops never saw it. Dismissed the way the Continue
	# button does, because a capture aimed at a window wants that window.
	if _main._election_panel != null and _main._election_panel.visible:
		_main._election_panel.hide()
		_main._clock.paused = false
	# So does a month's front page. Cleared with no note: a note would open the inbox beside the page.
	_main._hud.front_page.clear()
	_main._update_top_bar()


## main.gd marks these on every month elapsed; a screenshot moves state without a
## month elapsing, so it has to say so itself.
##
## V2.1a deleted the fourteen-name list that used to be here. It was a copy of
## main.gd's, made by copying it, and it drifted exactly as a copy does: V1.8
## found `_projects_panel` and `_campaign_panel` absent since V1.6f and V1.7a, so
## `--build` and `--campaign` had each been photographing a panel that refreshed
## once on frame 1 -- the same bug V1.3g had already found in this tool and fixed
## only for the panels that existed then. The registry knew all fourteen the
## whole time.
func _mark_panels_dirty() -> void:
	_main._windows.mark_all_dirty()


## V2.9, the twenty-ninth flag: the election result is the one modal moment and
## this is the only way to photograph it -- ticked to May 2027 with the modal
## LEFT OPEN (the _tick_months helper dismisses it, by design, for every other
## flag). The dim backdrop and the verdict-first ordering are the frame's claims.
func _stage_the_election() -> void:
	if _main == null or _main._clock == null:
		return
	var target: int = _main._clock.year * 12 + _main._clock.month + 16
	while _main._clock.year * 12 + _main._clock.month < target:
		_main._clock.advance_one_day()
	_main._update_top_bar()
	_through_the_polls()


## The polls-closed beat's Continue, as the player presses it -- unless the frame
## is of the beat itself (--polls-closed).
func _through_the_polls() -> void:
	if not _polls_closed and _main._election_panel.visible and _main._election_panel._title.text == tr("POLLS CLOSED"):
		_main._election_panel._cont.pressed.emit()


## V3.6: 41 months, the June 2029 double election -- the first plate with seat
## bars, so the one the tally exists on. The May 2027 presidential result fires
## on the way (the advance is manual, it does not stop for the pause) and its
## plate is replaced, which is the same read a player gets.
func _stage_the_tally() -> void:
	if _main == null or _main._clock == null:
		return
	var target: int = _main._clock.year * 12 + _main._clock.month + 41
	while _main._clock.year * 12 + _main._clock.month < target:
		_main._clock.advance_one_day()
	_main._update_top_bar()
	_through_the_polls()


func _impose_a_spread() -> void:
	var state = _main._state
	if state == null:
		return
	var viewer: String = _main._map_view.viewer_id()

	# Deliberately spread across the domain AND across the two directions, so the
	# frame answers both questions at once: does the ramp separate, and does a
	# measure aimed AT the player read the same as one the player aimed.
	var spread := {"DEU": 0.625, "ITA": 1.0, "ESP": 0.3}
	for target in spread.keys():
		if not state.nations.has(target):
			continue
		state.measures[Relations.directed_key(viewer, target)] = _terms(
			state, "tariff", float(spread[target])
		)
	# Mutual: the pair that must read at the top of the ramp rather than as clean,
	# which is the netting bug this layer's design note warns a later session about.
	if state.nations.has("ITA"):
		state.measures[Relations.directed_key("ITA", viewer)] = _terms(state, "tariff", 1.0)

	_main._map_view.queue_redraw()


func _terms(state, kind: String, severity: float) -> Dictionary:
	return {
		"action_id": "screenshot", "action_name": "Screenshot",
		"kind": kind, "severity": severity,
		"since_year": state.year, "since_month": state.month, "retaliated": true,
	}


## One rule in force, one proposal before the council, and the player in breach of
## the rule -- so the captured frame shows every section of the panel with real
## figures in it. Written straight into the register the way _impose_a_spread()
## writes measures, and for the identical reason: this is a dev tool looking at
## pixels, and going through the council's own schedule (an opening every
## PROPOSAL_INTERVAL_MONTHS, then VOTE_DELAY_MONTHS to a division) would mean
## capturing months into the run.
func _open_the_council() -> void:
	var state = _main._state
	if state == null or state.orgs.is_empty():
		return

	# V3.2: the first council org, sorted -- the tool stages ONE council view and
	# does not care which, so it takes the register's own order rather than
	# naming an id (an id here would be the cardinal sin in a dev tool, where it
	# would at least be honest about being one).
	var org_id: String = Orgs.council_ids(state)[0]
	var agenda: Array = _main._loader.org_proposals.get(org_id, [])
	if agenda.is_empty():
		return

	var proposal = null
	var pending = null
	for p in agenda:
		if not p.constraint.is_empty() and proposal == null:
			proposal = p
		elif pending == null:
			pending = p
	if proposal == null:
		return

	state.orgs[org_id]["rules"][proposal.id] = {
		"name": proposal.proposal_name,
		"field": String(proposal.constraint["field"]),
		"op": String(proposal.constraint["op"]),
		"value": float(proposal.constraint["value"]),
		"tolerance": float(proposal.constraint["tolerance"]),
		"severity": float(proposal.constraint["severity"]),
		"transfer_pct_gdp": 0.0,
		"since_year": state.year, "since_month": state.month,
	}
	if pending != null:
		state.orgs[org_id]["pending"] = {
			"proposal_id": pending.id, "name": pending.proposal_name,
			"summary": pending.summary, "months_left": 2,
			"player_vote": "against",
			"opened_year": state.year, "opened_month": state.month,
		}
	# V1.3e. A DIVISION THAT HAS ALREADY HAPPENED, not only one pending.
	#
	# The panel's new section says why each member voted as it did, and it reads
	# `last_vote`, which a pending proposal does not populate. Without this the
	# frame shows the section's absence rather than the section -- exactly the
	# three-"None"-captions frame --orgs was added to stop capturing.
	#
	# Built through the real vote path (Bloc.support and Bloc.vote_reason) rather
	# than by inventing a tally, because the one thing this frame has to check is
	# that the reasons the model produces group into camps a player can read.
	# A proposal that actually DIVIDES the council, scanned for rather than taken
	# in agenda order. The first version took the next proposal off the list and
	# got minimum_corporate_rate, which every member backs for the same reason --
	# a frame showing one camp of eight, which proves nothing about a section whose
	# whole job is to show the camps. --coerce's own argument about an all-zero
	# layer, one session later.
	var divided = null
	var fallback = null
	for p in agenda:
		if p.id == proposal.id or (pending != null and p.id == pending.id):
			continue
		if fallback == null:
			fallback = p
		# Divided ON THE VOTE, not only on the reason. A proposal every member backs
		# for the same reason is a frame of one camp; a proposal they split on shows
		# what the section is for even when the reason is the same word.
		var seen_for := false
		var seen_against := false
		for id in Orgs.members(state, org_id):
			if Orgs.support(state, state.nations[id], p) >= BlocK.SUPPORT_THRESHOLD:
				seen_for = true
			else:
				seen_against = true
		if seen_for and seen_against:
			divided = p
			break
	if divided == null:
		divided = fallback
	if divided != null:
		var votes := {}
		var reasons := {}
		var seats_for := 0
		var seats_against := 0
		var seats_total := 0
		for id in Orgs.members(state, org_id):
			var seats: int = Orgs.live_seats(state, org_id, id)
			seats_total += seats
			var backs: bool = Orgs.support(state, state.nations[id], divided) >= BlocK.SUPPORT_THRESHOLD
			votes[id] = Orgs.VOTE_FOR if backs else Orgs.VOTE_AGAINST
			reasons[id] = Orgs.vote_reason(state, state.nations[id], divided)
			if backs:
				seats_for += seats
			else:
				seats_against += seats
		state.orgs[org_id]["last_vote"] = {
			"proposal_id": divided.id, "name": divided.proposal_name,
			"org_id": org_id,
			"passed": float(seats_for) >= BlocK.PASS_SEAT_FRACTION * float(seats_for + seats_against),
			"seats_for": seats_for, "seats_against": seats_against,
			"seats_total": seats_total,
			"player_vote": String(votes.get(state.player_nation_id, "abstain")),
			"votes": votes, "reasons": reasons,
			"year": state.year, "month": state.month,
		}

	# So the burden, the penalty line and the breach caption are all non-zero.
	Orgs.tick_month(state, _main._loader)

	_main._windows.open("orgs")
	if _main._orgs_panel != null:
		_main._orgs_panel.mark_dirty()


## V4.5b2 T7. The contested council's four states, staged through the real sim
## commands (cast_vote, Council.bargain, set_agenda); the register is written
## directly only where no command creates the thing (a pending division, a
## ratifying treaty, a last_vote, an IOU awaiting a treaty) -- the way
## tests/test_orgs_panel.gd stages them. Proposals are named by id: this is a
## dev tool looking at one authored state, and the ids are the content it frames.
func _stage_contested_council() -> void:
	var state = _main._state
	var loader = _main._loader
	var org := "eu"
	if state == null or not state.orgs.has(org):
		return
	var player: String = state.player_nation_id
	var register: Dictionary = state.orgs[org]
	var others: Array = []
	for id in Orgs.members(state, org):
		if String(id) != player:
			others.append(String(id))
	others.sort()

	match _council_frame:
		"sponsored":
			var p = Orgs.proposal_by_id(loader, org, "investment_floor")
			if p == null:
				return
			var sponsor: String = p.sponsor
			register["pending"] = {
				"proposal_id": p.id, "name": p.proposal_name, "summary": p.summary,
				"org_id": org, "org_name": loader.orgs_by_id[org].name,
				"months_left": 2, "player_vote": Orgs.VOTE_ABSTAIN,
				"opened_year": state.year, "opened_month": state.month,
				"sponsor": sponsor,
			}
			# The sponsor's lobbying through its real path, as the opening runs it.
			var supports := {}
			for id in Orgs.members(state, org):
				if not state.nations[id].has_budget:
					supports[id] = Orgs.support(state, state.nations[id], p)
			var lobbied: Dictionary = Council.lobby(state, loader, sponsor, supports)
			if lobbied.is_empty():
				# A drive too low to turn anyone: write one so the frame still shows
				# the lobbied mark -- the layout is what this frame judges.
				for id in others:
					if id != sponsor:
						lobbied[id] = 0.1
						break
			register["pending"]["lobbied"] = lobbied
			Orgs.cast_vote(state, org, Orgs.VOTE_FOR)
			for id in others:
				if id != sponsor and not lobbied.has(id):
					Relations.adjust(state, player, id, 100.0, 0.0, 100.0)
					Council.bargain(state, org, id, CouncilK.CURRENCY_FAVOUR, CouncilK.ASK_FOR)
					break
		"treaty":
			var p = Orgs.proposal_by_id(loader, org, "cohesion_fund")
			if p == null:
				return
			register["pending"] = {
				"proposal_id": p.id, "name": p.proposal_name, "summary": p.summary,
				"org_id": org, "org_name": loader.orgs_by_id[org].name,
				"months_left": 2, "player_vote": Orgs.VOTE_ABSTAIN,
				"opened_year": state.year, "opened_month": state.month,
				"sponsor": p.sponsor,
			}
			# A previous division of another treaty that a veto killed.
			var q = Orgs.proposal_by_id(loader, org, "enlargement_preaccession_fund")
			var vetoers: Array = []
			for id in others:
				if id != "POL" and vetoers.size() < 2:
					vetoers.append(id)
			var votes := {}
			var reasons := {}
			for id in Orgs.members(state, org):
				var vetoes: bool = vetoers.has(id)
				votes[id] = Orgs.VOTE_AGAINST if vetoes else Orgs.VOTE_FOR
				if id != player:
					reasons[id] = Orgs.vote_reason(state, state.nations[id], q)
			register["last_vote"] = {
				"proposal_id": q.id, "name": q.proposal_name, "org_id": org,
				"passed": false, "decision": CouncilK.DECISION_UNANIMITY,
				"vetoed_by": vetoers, "sponsor": q.sponsor,
				"seats_for": 0, "seats_against": 0, "seats_total": 0,
				"player_vote": Orgs.VOTE_FOR, "votes": votes, "reasons": reasons,
				"year": state.year, "month": state.month,
			}
		"ratify":
			var p = Orgs.proposal_by_id(loader, org, "recovery_facility")
			if p == null:
				return
			register["ratifying"] = {
				"proposal_id": p.id, "name": p.proposal_name, "sponsor": p.sponsor,
				"months_left": 4, "nations": {player: CouncilK.RATIFY_PENDING},
			}
			# An IOU the player owes the sponsor, repaid only if the treaty clears.
			register["debts"] = [{
				"debtor": player, "creditor": p.sponsor,
				"made_on": state.year * 12 + state.month - 3,
				"months_left": CouncilK.IOU_EXPIRY_MONTHS, "awaiting": p.id,
			}]
		"chair":
			# Walk the calendar to a semester the player chairs rather than doing the
			# rotation's arithmetic here: presiding_nation() is the one authority.
			for i in 400:
				if Council.presiding_nation(state, loader, org) == player:
					break
				state.month += 1
				if state.month > 12:
					state.month = 1
					state.year += 1
			# The HUD clock reads the clock, not the state: move both.
			_main._clock.year = state.year
			_main._clock.month = state.month
			register["pending"] = {}
			for p in loader.org_proposals.get(org, []):
				if Orgs.set_agenda(state, loader, org, p.id):
					break
			_main._orgs_panel.set_section_open("agenda:" + org, true)

	_main._windows.open("orgs")
	if _main._orgs_panel != null:
		if _council_frame == "sponsored":
			_main._orgs_panel.set_section_open("room:" + org, true)
		_main._orgs_panel.mark_dirty()
		var scroller = _main._orgs_panel._body.get_parent()
		if scroller is ScrollContainer:
			scroller.scroll_vertical = 0
	# The top bar's Europe figure, refreshed the way main.gd does after an action.
	_main._update_top_bar()


## Fill the diary so a frame of it shows something. U6a.
##
## Three bookings and one act, because the strip draws three different things and
## a frame that only proves one of them is the class of frame --coerce exists to
## avoid: a booking in a future month, a KEPT appointment in the past (so the
## resolved styling is visible), and a cooldown expiry the player never entered,
## which is the headline -- dated state the game already carried and never showed.
##
## Through Calendar.book() and main.gd's own dispatch rather than by appending to
## the register, so the frame captures what the game produces rather than what a
## tool arranged.
func _fill_the_diary() -> void:
	var state = _main._state
	if state == null:
		return
	var loader = _main._loader
	var ns = state.player()

	# The act. Fires now, so its own cooldown becomes a future date on the strip.
	var partners: Array = state.nations.keys()
	partners.sort()
	for target_id in partners:
		if String(target_id) == ns.id:
			continue
		var acts := Diplomacy.available(state, loader.diplomatic_actions, ns.id, String(target_id))
		if acts.is_empty():
			continue
		Diplomacy.execute(state, loader.diplomatic_actions, acts[0], ns.id, String(target_id))
		break

	# A booking two months out, and a law next month.
	for spec in [
		{"months": 2, "day": 12, "kind": CalendarK.KIND_DIPLOMATIC},
		{"months": 1, "day": 19, "kind": CalendarK.KIND_LAW},
	]:
		var total: int = state.year * 12 + (state.month - 1) + int(spec["months"])
		var year: int = total / 12
		var month: int = total % 12 + 1
		if String(spec["kind"]) == CalendarK.KIND_LAW:
			var laws := Legislature.available(ns, loader.laws)
			if not laws.is_empty():
				Calendar.book(state, Calendar.make_entry(
					CalendarK.KIND_LAW, year, month, int(spec["day"]),
					"", "", String(laws[0].id)
				))
			continue
		for target_id in partners:
			if String(target_id) == ns.id:
				continue
			var acts := Diplomacy.available(state, loader.diplomatic_actions, ns.id, String(target_id))
			if acts.is_empty():
				continue
			# U6b: the person the visit actually meets, resolved the way
			# calendar_panel.gd resolves it at booking time. Without this the frame
			# proves nothing about the new label -- a capture of a field nobody
			# filled in is the pre-mutation frame V1.3g found in this same tool.
			# V2.4a: the booking carries its travel days, priced the way the panel
			# prices them, so the ribbon shows a hatched block and the diary shows
			# the span -- a frame of the meeting day alone proves nothing about
			# either.
			Calendar.book(state, Calendar.make_entry(
				CalendarK.KIND_DIPLOMATIC, year, month, int(spec["day"]),
				String(acts[0].id), String(target_id), "", "", "",
				String(loader.nations[String(target_id)].leader_person_id),
				Diplomacy.travel_days(loader, state.region_graph, ns.id, String(target_id))
			))
			break

	# One already kept, dated a fortnight ago, so the resolved styling is in the
	# frame too. Appended directly and resolved: a past date cannot be booked
	# through book(), which is the refusal the panel test asserts.
	var kept := Calendar.make_entry(
		CalendarK.KIND_RESHUFFLE, state.year, state.month, maxi(int(state.day) - 14, 1),
		"", "", "", "health", String(ns.coalition_party_ids[0]) if not ns.coalition_party_ids.is_empty() else ""
	)
	state.appointments.append(kept)
	Calendar.resolve(state, Calendar.verb_key(kept), true)


## V2.4b. A state visit lands, the scene opens over it: the window the player
## sees at arrival, with the leader's portrait and the first line on it. The
## arrival runs the REAL dispatch path (execute, resolve, open) so the frame
## proves the chain, not a panel fed by hand.
func _stage_a_summit() -> void:
	var state = _main._state
	var loader = _main._loader
	var ns = state.player()
	var visit = null
	for action in loader.diplomatic_actions:
		if String(action.id) == "state_visit":
			visit = action
	if visit == null:
		push_error("--summit: no state_visit content")
		return
	# A meeting two months out, kept by the same path the day tick uses --
	# execute() applies its effects and stamps the meeting register.
	Diplomacy.execute(state, loader.diplomatic_actions, visit, ns.id, "DEU")
	_main._open_summit("DEU", Budget.snapshot(state))
	_main._windows.mark_all_dirty()


## V2.4b. The one crisis that stops the clock: announced through the real
## register, then the month's own card path and the same enforce call the load
## path and the month tick use, so the frame shows the decision in the inbox --
## slid over the open tab since V5.1-c -- and the clock PAUSED. A capture of a
## pending event with the clock still running would prove the opposite of the
## flag's name. (Before V5.1-c's frame pass the card path was missing: the desk
## held the crisis and no card said so.)
func _stage_an_interrupt() -> void:
	var state = _main._state
	var loader = _main._loader
	var ns = state.player()
	var crisis = null
	for e in loader.events:
		if String(e.id) == "blackout_night":
			crisis = e
	if crisis == null:
		push_error("--interrupt: blackout_night did not load")
		return
	# The announce signature grew the month and the name map at V3.5; blackout_night
	# is non-sited, so both are inert -- filled exactly as tick_month fills them.
	var desk_before := {}
	for entry in ns.event_queue:
		desk_before[String(entry.get("event_id", ""))] = true
	var month_index := Events._absolute_month(int(state.year), int(state.month))
	Events.announce(ns, crisis, month_index, Events.region_names(ns, loader),
		load("res://src/sim/speakers.gd").resolve(state, ns, loader, crisis, month_index) if _speaker else "")
	_main._card_events(int(state.year), int(state.month), desk_before, Budget.snapshot(state))
	_main._enforce_interrupt()
	_main._update_top_bar()
	_main._windows.mark_all_dirty()


## Force the executive verdict the player loses on, and show the result screen the
## way main.gd shows it. V1.6 playability audit, finding V2.
##
## resolve_executive() is called for real and only `incumbent_largest` is flipped:
## the panel's `defeated` test reads that field and `ns.in_government`, so forcing
## those two is the whole of the difference between winning and losing. Every other
## figure on the plate is the one the real election produced.
##
## The clock is paused here rather than left running because main.gd pauses on any
## result -- and the frame is evidence about a screen the player cannot dismiss, so
## capturing it beside a running clock would misrepresent the state they are in.
func _lose_the_office() -> void:
	if _main == null or _main._election_panel == null:
		return
	var state = _main._state
	var ns = state.player()
	var party_list: Array = _main._loader.parties.get(ns.id, [])

	var result := Elections.resolve_executive(ns, party_list, state.year, state.month)
	result["incumbent_largest"] = false
	ns.in_government = false

	_main._clock.paused = true
	_main._election_panel.show_results([result])
	_main._election_panel.show()


## Press a panel's own Close button, then reopen its window. V1.6 playability
## audit, finding V3.
##
## Drives the real Button rather than calling hide() directly, because the claim
## being photographed is about what a click does -- calling hide() would prove only
## that a hidden Control is hidden. The second open() is the capture: it is the
## action a player takes to undo the mistake, and it does not work.
func _blank_a_window() -> void:
	if _main == null or _main._windows == null:
		return
	# V2.1a deleted the id -> member table that used to sit at the top of this
	# file. Its own comment said it existed because "there is no lookup from one to
	# the other", and window_manager.gd grew one this session -- so a fifth
	# hand-written list of panel names went with it.
	var frame = _main._windows.frame(_blank)
	if frame == null or frame._content == null:
		printerr("--blank: no panel for window id %s" % _blank)
		return
	var panel = frame._content

	_main._windows.open(_blank)
	for node in _descendants(panel):
		if node is Button and node.text == "Close" and node.visible:
			node.pressed.emit()
			break
	_main._windows.open(_blank)


func _descendants(node) -> Array:
	var out: Array = [node]
	for child in node.get_children():
		out.append_array(_descendants(child))
	return out


## Reach the term limit and let the simulation report it. V1.6 audit, V1.
##
## The dates are moved rather than the fourteen years played, because the bug was
## never about the road there: tick_month() appended nothing on this branch, so
## the plate this captures is the difference between a screen and no screen at all.
func _serve_out_the_last_term() -> void:
	if _main == null or _main._state == null:
		return
	var state = _main._state
	var ns = state.player()
	if ns.term_limit <= 0:
		printerr("--termlimit: %s has no term limit" % ns.id)
		return

	ns.terms_served = ns.term_limit
	ns.next_executive_year = state.year
	ns.next_executive_month = state.month
	# Out of the way, so only the executive branch fires and the frame shows one
	# thing rather than a legislative result stacked above it.
	ns.next_election_year = state.year + 50

	var results := Elections.tick_month(state, _main._loader)
	if results.is_empty():
		printerr("--termlimit: the term limit reported nothing -- that IS finding V1")
		return
	_main._clock.paused = true
	_main._election_panel.show_results(results)
	_main._election_panel.show()


## V1.6e. Backs the largest sector at full intensity and runs sixty months -- the
## capital's own t90 -- so the frame shows a programme that has ARRIVED rather than one
## that has just been signed.
##
## Sixty and not twenty-four, which is this flag's whole argument: every figure this
## session adds is a lag, and V1.6b's screenshot pass already found the opposite error
## (a flag that ticked 48 months and ran PAST the thing it existed to photograph). Here
## the risk is the other way round, so the horizon is the model's own time constant
## rather than a round number.
##
## No panel re-sync, unlike --redistribute, and the difference is worth stating: this
## verb does not go through Budget.commit() at all. It writes its own register and the
## cost arrives as a computed line, so budget_panel.gd's stale `_pending` -- the live bug
## docs/tax-model.md section 11 records -- cannot be reached from here.
func _back_the_biggest_sector() -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()

	var best := ""
	var best_output := -1.0
	for sector in ns.sector_investment.keys():
		var out: float = float(ns.sector_output.get(sector, 0.0))
		if out > best_output:
			best_output = out
			best = String(sector)

	var action = null
	for a in _main._loader.investment_actions:
		var terms: Dictionary = a.effects.get("investment", {})
		if String(terms.get("op", "")) != "invest" or String(terms.get("sector", "")) != best:
			continue
		if action == null or float(terms["intensity"]) > float(action.effects["investment"]["intensity"]):
			action = a
	if action != null:
		Investment.execute(state, ns, _main._loader.investment_actions, action)
	_tick_months(60)

	# *** AND THE PANEL HAS TO BE SCROLLED, WHICH IS THE FOURTEENTH SCREENSHOT PASS'S
	# FIND. *** The first frame of this flag showed the ledger reading a live 0.654 % of
	# GDP and +0.513 %/yr -- and every visible sector row saying "No state programme",
	# because the sector the flag had just backed is the LAST of the three and sits below
	# the fold of a panel whose whole body scrolls. The figures were right and the frame
	# was still evidence for the wrong claim. Scrolled to the bottom, the services row and
	# its withdrawal button are on screen.
	#
	# This is the tool's own bug rather than the panel's: companies_panel.gd scrolls by
	# design, which is its stated answer to the fold nation_panel.gd has paid for three
	# times, and a player reaches the row by dragging.
	if _main._companies_panel != null:
		_main._companies_panel.scroll_to_bottom()


## V1.6f. Begins the two projects the content gate permits, then runs far enough for
## the SHORTER of them to open and the longer to be visibly still building -- so one
## frame carries both halves of this lever: a bill being paid for work in progress, and
## a payoff that has arrived and is still being delivered.
##
## THE HORIZON IS READ OFF THE CONTENT RATHER THAN WRITTEN HERE, and that is this
## flag's whole argument. V1.6b's pass found a flag that ticked 48 months and ran PAST
## what it existed to photograph; V1.6e's found the opposite, a flag that could have
## stopped short of the model's own time constant. A project's build length is authored,
## so a number typed here would be a third copy of it and would go stale the first time
## the ladder moved. It ticks the shortest build plus a year -- long enough for the
## payoff to be visible through economy_constants.SHIFT_ADJUST, short enough that the
## longest project is still under construction.
##
## No panel re-sync, for --invest's reason exactly: this verb does not go through
## Budget.commit() either, so budget_panel.gd's stale `_pending` cannot be reached.
## V1.7a. Ticks to the month the run-up opens, puts the two cheapest efforts into the
## field, then ticks four more months so there is an accrual to read and a bill to
## print. Through Campaign.execute() rather than by writing the register, so the frame
## shows what a click produces -- including the bloc offsets the price is made of.
##
## STOPS FOUR MONTHS SHORT OF THE VOTE, and that is deliberate. Campaign.tick_month()
## CLEARS the whole register the month the window shuts, so a flag that ticked past the
## election would photograph an empty panel and a zero bill -- V1.6b's flag ticking 48
## months and running past the thing it existed to capture, in a new place. The one
## surface where the register is visible is inside the run-up.
## The nation's regions, freshest first. tour_probe.gd's T2 measured the capital as
## the arg-max fresh factor in eight of ten nations; this is the same read, ranked.
func _ranked_sites(ns) -> Array:
	var scored := []
	for rid in ns.region_pop_share:
		scored.append({"id": String(rid), "fresh": Campaign.fresh_factor(ns, _main._loader, _main._state.region_graph, String(rid))})
	scored.sort_custom(func(a, b): return float(a["fresh"]) > float(b["fresh"]))
	var out := []
	for entry in scored:
		out.append(String(entry["id"]))
	return out


func _open_the_campaign() -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()

	var to_open: int = Campaign.months_to_election(state, ns) - CampaignK.CAMPAIGN_WINDOW_MONTHS
	if to_open > 0:
		_tick_months(to_open)
	if not Campaign.is_open(state, ns):
		printerr("--campaign: the run-up did not open (%d months to the vote)" % Campaign.months_to_election(state, ns))
		return

	# Cheapest first, so the concurrency gate admits two rather than one expensive one.
	var starts: Array = []
	for a in _main._loader.campaign_actions:
		var terms: Dictionary = a.effects.get("campaign", {})
		if String(terms.get("op", "")) == "start":
			starts.append(a)
	starts.sort_custom(func(x, y):
		return (
			float(x.effects["campaign"]["cost_eur_per_k_pop_month"]) < float(y.effects["campaign"]["cost_eur_per_k_pop_month"])
		)
	)

	# V2.6b2: each started effort takes the next-ranked fresh site, so the frame shows
	# the tour actually spreading rather than two efforts camped on the capital.
	var sites := _ranked_sites(ns)
	var next_site := 0
	var begun := 0
	for a2 in starts:
		var site := ""
		if next_site < sites.size():
			site = String(sites[next_site])
			next_site += 1
		if Campaign.execute(state, ns, _main._loader, a2, site).get("applied", false):
			begun += 1
	if begun == 0:
		printerr("--campaign: no effort could be started")
		return

	_tick_months(4)

	# NOT scrolled, where --build and --invest both are, and the first frame is why. This
	# panel's TOP is the half a reader has to check -- the months to the vote and the
	# campaign bill, which is the row the budget panel's own campaign line must agree
	# with -- and pinning to the bottom put both off the frame and opened on a sentence
	# cut in half. V1.6e's correction has a direction as well as a subject: scroll to
	# where the flag's own claim is, and here that is the ledger.


## V1.7b. Two promises made in the run-up, an election crossed, and one of them broken
## for a year -- because the row a reader has to check is "broken N of M months", and
## every cheaper version of this flag renders identically to no promise at all.
##
## COMMITS `managed` FIRST, and that is not decoration. The promises bind the term the
## run-up wins, so the flag has to survive an executive election to reach a single month
## the register charges on; tools/balance_probe.gd's `managed` is the budget that does.
## A flag that lost the vote would photograph a run that had ended.
##
## SCROLLED TO THE BOTTOM, where --campaign deliberately is not. The promises section is
## the last thing on this panel, so the ledger --campaign checks and the promises this
## flag checks are at opposite ends of one scroll. V1.6e's correction has a DIRECTION as
## well as a subject, and here the two flags need opposite ones.
func _make_and_break_a_promise() -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()

	_commit_delta({"defence": -1.4}, {"vat": 3.0})

	var to_open: int = Campaign.months_to_election(state, ns) - CampaignK.CAMPAIGN_WINDOW_MONTHS
	if to_open > 0:
		_tick_months(to_open)

	var made := 0
	for a in _main._loader.pledges:
		if Pledges.execute(state, ns, _main._loader.pledges, a).get("applied", false):
			made += 1
	if made == 0:
		printerr("--pledge: no promise could be made (%d months to the vote)" % Campaign.months_to_election(state, ns))
		return

	# Past the vote and into the term the promises bind.
	_tick_months(CampaignK.CAMPAIGN_WINDOW_MONTHS + 2)
	if not ns.in_government:
		printerr("--pledge: the incumbent lost the vote, so no promise ever came due")
		return

	# Break them: the income tax up and the health line down, which is exactly what the
	# tax lock and the health guarantee forbid.
	_commit_delta({"health": -4.0}, {"income": 8.0})
	_tick_months(12)

	var broken := 0
	for entry in ns.pledges:
		broken += int(entry["breach_months"])
	if broken == 0:
		printerr("--pledge: nothing was broken, so the frame shows a promise being kept")

	if _main._campaign_panel != null:
		_main._campaign_panel.scroll_to_bottom()


## balance_probe.gd's nation-relative deltas, through the real Budget.commit() so the
## frame shows a budget the player could have set.
func _commit_delta(spending: Dictionary, taxes: Dictionary) -> void:
	var state = _main._state
	var ns = state.player()
	var pending := {
		"tax_rates_pct": ns.tax_rates_pct.duplicate(),
		"spending_pct_gdp": ns.spending_pct_gdp.duplicate(),
	}
	for key in taxes:
		pending["tax_rates_pct"][key] = float(pending["tax_rates_pct"].get(key, 0.0)) + float(taxes[key])
	for key in spending:
		pending["spending_pct_gdp"][key] = float(pending["spending_pct_gdp"].get(key, 0.0)) + float(spending[key])
	Budget.commit(state, pending)


## `tick` false (--works-full): the works are started today and nothing runs, so every slot is taken.
func _break_ground(tick := true) -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()

	# Longest first, so the one still building at capture time is the big one. Started
	# through Projects.execute() rather than by writing the register, so the frame shows
	# what a click produces -- including the bloc offsets the price is made of.
	var starts: Array = []
	for a in _main._loader.project_actions:
		var terms: Dictionary = a.effects.get("project", {})
		if String(terms.get("op", "")) == "start" and a.offered:  # a withdrawn work is not on offer
			starts.append(a)
	starts.sort_custom(func(x, y):
		return (
			int(x.effects["project"]["build_months"]) > int(y.effects["project"]["build_months"])
		)
	)

	var shortest := 0
	for a2 in starts:
		if Projects.execute(state, ns, _main._loader.project_actions, a2).get("applied", false):
			shortest = int(a2.effects["project"]["build_months"])
	if shortest <= 0:
		printerr("--build: no project could be started")
		return

	if tick:
		_tick_months(shortest + 12)
	# The ticked months raise the front pages over the map and the page; a frame of the works wants the page.
	_main._hud.front_page.dismiss()

	# Scrolled for --invest's reason, and it applies harder here: Public Works lists
	# what is building, what is finished and what is left, so the finished section --
	# the one this flag exists to photograph -- is below both of the others.
	if _main._projects_panel != null:
		_main._projects_panel.scroll_to_bottom()


## V2.2b. The register's readout -- no state to stage, so the frame IS the check:
## the panel builds, the five-column ledger holds its widest region name
## ("Provence-Alpes-Côte d'Azur"), and the partition rows agree with the table
## under them.
func _open_the_partition() -> void:
	_main._windows.open("region")


## V2.5. Ten years of divergence, then the Region panel -- which opens at the TOP
## of its scroll by default, and that is where this flag wants to be: the partition
## rows are the first thing on the panel and the league table runs off the fold,
## which is the direction V1.6e's correction is about. No scroll handling, because
## `_open_the_partition()` has none -- the panel's own default is the frame's claim.
func _let_the_regions_diverge() -> void:
	_tick_months(120)
	_main._windows.open("region")


## V2.7, the twenty-sixth flag. Ten years through the real clock so the network
## term has moved the shares the accessibility index reads, then the Region panel
## scrolled to the LEAGUE TABLE -- V1.6e's correction has a direction per flag,
## and the claim this frame exists to check is the eighth column, which is in the
## table and not in the partition above it.
func _show_the_network() -> void:
	_tick_months(120)
	_main._windows.open("region")
	_main._region_panel.scroll_to_bottom()


## V2.8. Two orders through the real verb, the real clock past the shorter
## build, the panel open on the mix. Sites come from the register's own cities
## -- a frame proving the mix moved should not assume a coordinate of its own.
func _show_the_energy() -> void:
	var state = _main._state
	var ns = state.player()
	var loader = _main._loader
	var access: Dictionary = Regions.accessibility_for(
		ns, state.regions.get(ns.id, []), state.region_graph)
	var weights: Dictionary = {}
	for region in loader.regions.get(ns.id, []):
		weights[region.id] = Migration.region_share(ns, region.id)
	var solar = null
	var gas = null
	for a in loader.energy_actions:
		if a.id == "order_solar_park":
			solar = a
		if a.id == "order_gas_ccgt":
			gas = a
	var region_ids: Array = loader.regions.get(ns.id, [])
	var home := ""
	var away := ""
	if region_ids.size() >= 2:
		home = String(region_ids[0].id)
		away = String(region_ids[1].id)
	var home_pt := Vector2(2.3522, 48.8566)
	var away_pt := Vector2(4.35, 43.30)
	for region in loader.regions.get(ns.id, []):
		if String(region.id) == home and region.cities.size() > 0:
			home_pt = region.cities[0].lonlat
		if String(region.id) == away and region.cities.size() > 0:
			away_pt = region.cities[0].lonlat
	if solar != null and home != "":
		Energy.execute(state, ns, loader, loader.energy_actions, solar,
			home_pt, home, "", access, weights)
	if gas != null and away != "":
		Energy.execute(state, ns, loader, loader.energy_actions, gas,
			away_pt, away, "", access, weights)
	# Past solar's 12-month build and not past gas's 30: one glyph running, one
	# building, and the mix ledger carrying both.
	_tick_months(14)
	_main._windows.open("energy")


## V2.8. Two orders at real register coordinates through the real verb, ticked
## past solar's build so one glyph is FILLED and one HOLLOW, then placement armed
## so the reticle is on the frame too.
func _place_the_plants() -> void:
	var state = _main._state
	var ns = state.player()
	var loader = _main._loader
	var access: Dictionary = Regions.accessibility_for(
		ns, state.regions.get(ns.id, []), state.region_graph)
	var weights: Dictionary = {}
	for region in loader.regions.get(ns.id, []):
		weights[region.id] = Migration.region_share(ns, region.id)
	var solar = null
	var gas = null
	for a in loader.energy_actions:
		if a.id == "order_solar_park":
			solar = a
		if a.id == "order_gas_ccgt":
			gas = a
	# Real register coordinates, but deliberately NOT each region's principal
	# city: at the France fit the first screenshot pass buried the filled glyph
	# under Paris's own 9.6px city dot, and a frame whose claim is the GLYPH
	# cannot stage it where a bigger glyph already lives. Each region's LAST
	# named city is a real place the register vouches for and a clear canvas.
	var ranked: Array = loader.regions.get(ns.id, []).duplicate()
	var home = ranked[0] if ranked.size() > 0 else null
	var away = ranked[1] if ranked.size() > 1 else null
	var home_pt := Vector2(2.3522, 48.8566)
	var away_pt := Vector2(4.35, 43.30)
	if home != null and home.cities.size() > 0:
		home_pt = home.cities[home.cities.size() - 1].lonlat
	if away != null and away.cities.size() > 0:
		away_pt = away.cities[away.cities.size() - 1].lonlat
	if solar != null and home != null:
		Energy.execute(state, ns, loader, loader.energy_actions, solar,
			home_pt, String(home.id), "", access, weights)
	if gas != null and away != null:
		Energy.execute(state, ns, loader, loader.energy_actions, gas,
			away_pt, String(away.id), "", access, weights)
	_tick_months(14)
	# France fit: the map's cover fit is the whole planet; this frame's claim is
	# two glyphs a few hundred pixels apart, not the world.
	var view = _main._map_view
	var centre := Vector2((home_pt.x + away_pt.x) * 0.5, (home_pt.y + away_pt.y) * 0.5)
	view.center_on_lonlat(centre.x, centre.y)
	view.zoom_by(6.0, view.size / 2.0)
	view.begin_placement()
	# The reticle draws at the pointer, and a batch capture cannot control where the
	# OS left it. It follows a pushed motion (placement_reticle.gd's _input), so push
	# one -- without warping the author's real cursor. A quarter of the way down the
	# frame, not the centre: the month's briefing card sits over the centre and would
	# hide the cue this frame exists to show.
	var centre_motion := InputEventMouseMotion.new()
	var frame: Rect2 = view.get_global_rect()
	centre_motion.position = Vector2(frame.get_center().x, frame.position.y + frame.size.y * 0.25)
	centre_motion.global_position = centre_motion.position
	view.get_viewport().push_input(centre_motion)


## V2.6a. Ten years through the real clock -- _tick_months() drives
## advance_one_day(), so the top bar's date agrees with the population figures
## beside it (V1.4c's fix, and every hand-rolled month loop before it got this
## wrong). The City panel opens on its LIST view by default -- show_city() is
## never called, so `_city_id` stays "" and `_build_list()` runs -- and the
## ranked-by-population rows sit at the TOP of the scroll with no explicit
## scroll call needed, `_open_the_partition()`'s own precedent: the claim this
## flag exists to photograph is the ranking itself, so the panel's own default
## view IS the frame V1.6e's per-flag direction asks for.
func _let_the_people_move() -> void:
	_tick_months(120)
	_main._windows.open("region")


## V2.2b, the map's own route driven end to end. Paris's coordinate is read from
## the register rather than hardcoded, because a frame proving the register draws
## should not assume a number of its own; the zoom doubles past CITY_MIN_ZOOM so
## the crosses separate; the hover is set on the control the way --hover-project
## sets its marker, because the label is the one thing the hit-test suites cannot
## see; and the panel opens through show_city(), main.gd's own click path.
func _point_at_the_capital() -> void:
	var lonlat := Vector2(2.3522, 48.8566)  # Paris, if the register somehow lacks it
	for region in _main._loader.regions.get("FRA", []):
		for city in region.cities:
			if city.id == "FR1_paris":
				lonlat = city.lonlat
	var view = _main._map_view
	view.center_on_lonlat(lonlat.x, lonlat.y)
	view.zoom_by(2.0, view.size / 2.0)
	view._hovered_city = "FR1_paris"
	view.queue_redraw()
	_main._region_panel.open_city("FR1_paris")


## V1.7c. A referendum called and left in flight, so the law panel's pending block is
## on the frame with a live countdown and a live yes share.
##
## NOT TICKED PAST THE VOTE, and that is the flag's whole claim. A resolved referendum
## renders as an ordinary result summary, which is a frame of the machine V1.2c already
## shipped; what V1.7c added is the state BETWEEN the division and the answer, and that
## exists for exactly REFERENDUM_DELAY_MONTHS. Ticked to roughly half of it so the
## countdown reads a number that is neither its start nor its end -- V1.6f's own bug,
## where a project hover printed "12 of 96 months" and a reader could not tell which
## twelve.
##
## SCROLLED TO THE TOP, where --pledge is scrolled to the bottom: the pending block is
## the first thing on the law panel by construction, because while a referendum is
## running it is the only thing the list of proposable laws cannot say. V1.6e's
## correction has a direction per flag.
func _call_a_referendum() -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()

	var law = null
	for candidate in Legislature.available(ns, _main._loader.laws):
		if Legislature.can_put_to_referendum(ns, candidate):
			law = candidate
			break
	if law == null:
		printerr("--referendum: no amendment could be put to the country")
		return

	Legislature.propose(state, _main._loader, law, false, true)
	var result := Division.divide(state, _main._loader)  # V5.2 b+ R2: tabled, then staged straight to its division
	if not bool(result.get("referendum_called", false)):
		printerr("--referendum: the assembly refused %s (%d of %d)" % [
			law.id, int(result.get("yes_seats", 0)), int(result.get("seats_total", 0))
		])
		return

	_tick_months(int(ReferendumK.REFERENDUM_DELAY_MONTHS / 2))
	if not Referendum.is_pending(ns):
		printerr("--referendum: the vote resolved before the frame was taken")



## V1.1e. A bill the second chamber refuses, so the law panel's held block and the
## result summary's second tally both have something live on them.
##
## Scrolled to the TOP, and the direction is the flag's own rather than the panel's --
## docs/sector-model.md's V1.6e correction with docs/campaign-model.md's V1.7a addition.
## A held bill gets its own block above the law list, the way a pending referendum does,
## so the top is where this flag's claim is. `--court` below wants the same end for a
## different reason: the result summary is up there too.
func _lose_the_senate() -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()
	var party_list: Array = _main._loader.parties.get(ns.id, [])

	for law in Legislature.available(ns, _main._loader.laws):
		if law.constitutional:
			continue
		if not bool(Legislature.resolve_vote(ns, party_list, law, false)["passed"]):
			continue
		if bool(Legislature.resolve_upper(ns, party_list, law)["passed"]):
			continue
		Legislature.propose(state, _main._loader, law)
		var result := Division.divide(state, _main._loader)  # V5.2 b+ R2: tabled, then staged straight to its division
		if not bool(result.get("held_by_upper", false)) and not bool(result.get("blocked_by_upper", false)):
			printerr("--senate: %s was not refused: %s" % [law.id, result])
			return
		# A few months off the clock, so the held block reads a countdown that has
		# actually counted rather than the number the content authored.
		_tick_months(3)
		return
	printerr("--senate: no proposable law is carried by the Assembly and refused by the Senat")


## V1.1e. A bill both chambers carry and the court strikes down. The one flag in this
## file whose frame is meant to show the player something they could have READ in
## advance: the forecast line on the law row says the court would strike it, and the
## result summary then says it did, with the same two numbers.
func _lose_the_court() -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()
	var party_list: Array = _main._loader.parties.get(ns.id, [])

	for law in Legislature.available(ns, _main._loader.laws):
		if law.constitutional or not Judiciary.strikes_down(ns, law):
			continue
		if not bool(Legislature.resolve_vote(ns, party_list, law, false)["passed"]):
			continue
		if not bool(Legislature.resolve_upper(ns, party_list, law)["passed"]):
			continue
		Legislature.propose(state, _main._loader, law)
		var result := Division.divide(state, _main._loader)  # V5.2 b+ R2: tabled, then staged straight to its division
		if not bool(result.get("struck_down", false)):
			printerr("--court: %s was not struck down: %s" % [law.id, result])
		return
	printerr("--court: no proposable law is carried by both chambers and struck by the court")
## V1.7c. The electoral system changed by an ORDINARY Act, and then an assembly actually
## elected under it -- which is the only thing that shows the change happened, because
## the register itself is one string.
##
## TICKS PAST JUNE 2029, France's next legislative election, because that is when the
## new method first allocates a seat. A flag that stopped at the vote would photograph
## an unchanged assembly under a changed rule and prove nothing, which is V1.6f's
## all-zero-data-layer argument in a new place.
func _reform_the_ballot() -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()

	var law = null
	for candidate in Legislature.available(ns, _main._loader.laws):
		if candidate.effects.get("institutional", {}).has("election_system"):
			law = candidate
			break
	if law == null:
		printerr("--electoral: no electoral-reform Act is proposable")
		return

	var before: String = ns.election_system
	Legislature.propose(state, _main._loader, law, false)
	var result := Division.divide(state, _main._loader)  # V5.2 b+ R2: tabled, then staged straight to its division
	if not bool(result.get("passed", false)):
		printerr("--electoral: the assembly refused %s (%d of %d)" % [
			law.id, int(result.get("yes_seats", 0)), int(result.get("seats_total", 0))
		])
		return
	if ns.election_system == before:
		printerr("--electoral: the Act passed and the system did not move")
		return

	# Past the next legislative election, so the assembly on the frame is one this
	# method elected. France's is June 2029 against a January 2026 start.
	var to_vote: int = (ns.next_election_year - state.year) * 12 + (ns.next_election_month - state.month) + 1
	if to_vote > 0:
		_tick_months(to_vote)

## V1.8. Put a crisis on the desk and stop with the deadline still running.
##
## ANNOUNCED DIRECTLY rather than waited for, and that is the honest way round: the
## hazard is a pure function of (nation, event, absolute month), so waiting for one to
## draw would mean ticking an unknown number of months and photographing whatever the
## hash happened to pick. Every other state-mutating flag in this file does the same --
## `--coerce` imposes a measure rather than waiting for the agenda to.
##
## The event chosen is the one with a SUBJECT, because the subject line is the half of
## this panel that nothing else in the game does: `subject_office` is content, the person
## is resolved from U6b's register at card time, and a frame with no name in it would
## prove nothing about that path.
const HORIZON_MONTHS := 48


func _put_a_crisis_on_the_desk() -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()

	# TICKED UNTIL ONE ARRIVES RATHER THAN ANNOUNCED DIRECTLY, and the first version of
	# this flag did announce: it wrote the register and then ticked a month, which put a
	# correct panel on screen and left THE MESSAGE CARD UNEXERCISED -- main.gd only cards
	# an event that was absent before the tick and present after it, so a pre-announced
	# one is already pending when _card_events() looks. The frame showed an empty column
	# beside a live crisis, which is precisely the half of this surface U5a built the
	# column for. Waiting is affordable because the hazard is deterministic: the first
	# event of a new game arrives on a fixed month, so this loop is not a search.
	for _m in range(HORIZON_MONTHS):
		_tick_months(1)
		if Events.is_pending(ns):
			break
	if not Events.is_pending(ns):
		printerr("--event: no event arrived inside %d months" % HORIZON_MONTHS)
		return
	var ev = Events.pending_event(ns, _main._loader)
	if ev != null and not ev.has_subject():
		# Not a failure -- it is a fact about which event drew first, and the subject
		# line is the half of this panel nothing else in the game does, so a frame
		# without one proves less.
		printerr("--event: '%s' names no subject, so the frame shows no person" % ev.id)


## V3.5. A sited crisis on the desk, with its place in the title.
##
## `--event`'s sibling, and separate from it because the two flags want DIFFERENT
## first arrivals: --event stops at whatever draws and only notes a missing
## subject, while this loop's whole claim is the place suffix, so it keeps ticking
## until ANY entry on the desk is one the hazard SITED. That wait is a fixed month,
## not a search -- the hazard is pure in (nation, event, month), events.gd's own
## argument -- and the non-sited events met on the way lapse on their own
## respond_months and cooldown, because answering one would put a row in the
## ledger that this frame's `--open events` companion would then not explain.
func _put_a_sited_crisis_on_the_desk() -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()
	# 240 rather than --event's 48: the flood is a 0.06 draw competing for the
	# four-entry desk and its own cooldown, and the horizon has to cover a run of bad hashes
	# rather than the mean of them. The re-run measured ~10 draws in 168 months,
	# so the deterministic sequence lands well inside this.
	var horizon := 240
	for _m in range(horizon):
		_tick_months(1)
		# The register only gains region_id on a sited announce, so the key is the
		# honest marker -- checking the event content here would be a second opinion
		# about what sited means.
		# ANY entry: the desk is severity-ordered, so a sited flood can sit behind
		# a more severe head and the head alone would miss it.
		for entry in ns.event_queue:
			if entry.has("region_id"):
				return
	printerr("--climate: no sited event drew inside %d months" % horizon)


## --consequence (V5.1-d1b): a quiet event answered through the Events window, then
## its month closed by the clock, so the close's consequence card is in the inbox.
func _answer_and_close_the_month() -> void:
	var ns = _main._state.player()
	for ev in _main._loader.events:
		if not bool(ev.interrupt) and not ev.choices.is_empty():
			Events.announce(ns, ev, Events._absolute_month(int(_main._state.year), int(_main._state.month)),
				Events.region_names(ns, _main._loader))
			_main._events_panel._on_choose(ev, ev.choices[0])
			break
	var month: int = _main._clock.month
	while _main._clock.month == month:
		_main._clock.advance_one_day()


## The other end of the same panel, and it wants the opposite scroll.
##
## V1.6e's screenshot correction says to scroll to where the flag's own claim is, and
## V1.7b sharpened it to a direction PER FLAG rather than per panel. This is that a
## second time on one surface: the pending block is at the top and the ledger is at the
## bottom, so `--event` opens on the question and `--event-answered` opens on the record.
##
## Answers the crisis rather than letting it lapse, and then lets a SECOND one lapse, so
## the ledger shows both kinds of row -- a decision the player made and a decision the
## clock made for them. A frame of one kind would leave the "No answer given" styling as
## dead code, which is exactly what U6a's own pass caught on the diary strip.
func _answer_a_crisis() -> void:
	var state = _main._state
	if state == null:
		return
	var ns = state.player()
	if _main._loader.events.size() < 2:
		printerr("--event-answered: fewer than two events in the content")
		return

	var first = _main._loader.events[0]
	# The announce signature grew the month and the name map at V3.5; the shipped
	# content is non-sited, so both are inert -- filled as tick_month fills them.
	Events.announce(ns, first, Events._absolute_month(int(state.year), int(state.month)),
		Events.region_names(ns, _main._loader))
	var answered := ""
	for c in first.choices:
		if not bool(c["is_default"]):
			answered = String(c["id"])
			break
	# By id, not the head: a more severe entry already on the desk would be the head,
	# and choose() would then answer THAT entry (or nothing, for a choice id it lacks).
	Events.answer(state, _main._loader, String(first.id), answered)

	var second = _main._loader.events[1]
	ns.event_category_quiet = {}
	Events.announce(ns, second, Events._absolute_month(int(state.year), int(state.month)),
		Events.region_names(ns, _main._loader))
	_tick_months(second.respond_months + 1)

	if ns.event_history.size() < 2:
		printerr("--event-answered: the ledger holds %d rows, expected two" % ns.event_history.size())
	if _main._events_panel != null:
		_main._events_panel.show_group(_main._events_panel.DECIDED)  # the record, not the question


## V2.6b1. A demonstration that has actually happened, on the map, in the place the
## model put it.
##
## TICKS UNTIL AN ACT FIRES rather than a fixed number of months, which is V1.8's own
## correction: --event announced the register directly and then ticked, so main.gd
## never carded anything and the frame showed an empty column beside a live crisis.
## Affordable for the same reason it was there -- the agent is deterministic, so
## "until it fires" terminates at a known month rather than gambling.
##
## The ring is gated on UNREST_THRESHOLD_PCT, the same bar src/ui/economy_panel.gd's
## own line uses, so a frame taken before the unions organise would show a city and no
## ring and prove nothing about the thing this flag exists to photograph.
## The player's first running effort's meeting city, with its lonlat -- the ring the
## map draws while a campaign is in the field. Empty when nothing is running.
func _campaign_meeting_target() -> Dictionary:
	var state = _main._state
	if state == null:
		return {}
	var ns = state.player()
	var running: Array = Campaign.running(ns)
	if running.is_empty():
		return {}
	var site := Campaign.site_of(ns, String(running[0]))
	if site == "":
		return {}
	var city = Campaign.principal_city(_main._loader, ns, site)
	if city == null:
		return {}
	return {"city_id": String(city.id), "lonlat": city.lonlat}


func _site_the_demonstration() -> void:
	var state = _main._state
	if state == null:
		return
	# V2.6b2: a campaign effort in the field owns the map's ring when unrest is
	# quiet -- the flag photographs whatever ring the staged state actually has, and
	# only provokes the unions when there is no campaign ring to take. The staged
	# campaign's timeline is kept either way: ticking to a demonstration would
	# photograph a month the --campaign staging never lived in.
	var staged := _campaign_meeting_target()
	# `.get` rather than `[` -- the dictionary is EMPTY when no campaign is in the
	# field, which is bare `--site`'s whole path: V2.6b2 wrote this check against its
	# own `--campaign --site` pass and the bare flag crashed here until V2.6c ran it.
	if String(staged.get("city_id", "")) != "":
		var view0 = _main._map_view
		view0.center_on_lonlat(staged["lonlat"].x, staged["lonlat"].y)
		view0.zoom_by(4.0, view0.size / 2.0)
		view0.refresh_cities()
		view0._hovered_city = String(staged["city_id"])
		view0.queue_redraw()
		return
	_provoke_the_unions()

	var ns = state.player()
	var region_list: Array = state.regions.get(ns.id, [])
	var report: Dictionary = Unrest.site_report(ns, region_list,
		Regions.accessibility_for(ns, region_list, state.region_graph),
		state.project_sited_pct.get(ns.id, {}))
	var guard := 0
	while (state.unrest_acts.is_empty() or String(report["city_id"]) == "") and guard < 120:
		_tick_months(1)
		guard += 1
		ns = state.player()
		report = Unrest.site_report(ns, region_list,
			Regions.accessibility_for(ns, region_list, state.region_graph),
			state.project_sited_pct.get(ns.id, {}))
	if state.unrest_acts.is_empty():
		printerr("--site: no act fired in %d months, so there is nothing to photograph" % guard)
		return
	if String(report["city_id"]) == "":
		printerr("--site: the unions are out and the register names no place -- a nation with a flat signal cannot be sited")
		return

	var lonlat := Vector2.ZERO
	for region in region_list:
		for city in region.cities:
			if String(city.id) == String(report["city_id"]):
				lonlat = city.lonlat
	var view = _main._map_view
	view.center_on_lonlat(lonlat.x, lonlat.y)
	# Closer than --city's 2.0. The ring is the radius plus three pixels and the
	# smallest cities clamp at a radius of two, so at the city flag's zoom the mark
	# this flag exists to photograph is five pixels wide among several hundred
	# crosses -- V1.6e's correction, which is about scrolling to where the flag's own
	# claim is and applies to a map's zoom exactly as it does to a panel's scroll.
	view.zoom_by(4.0, view.size / 2.0)
	# Explicit, though the monthly hook in main.gd now rebuilds it too: every
	# state-mutating flag since --coerce got away with writing behind a view that had
	# already refreshed, which is the tool's own V1.3g bug.
	view.refresh_cities()
	# The hover is set the way --hover-project and --city set theirs: the label is the
	# one half of this mark a headless suite structurally cannot see.
	view._hovered_city = String(report["city_id"])
	view.queue_redraw()


## --front-page: the card over a hand-fed entry and hand-fed headlines, worded as
## Content's drafts word them (data/headlines/ is not on main yet), the played
## nation's first and last outlets standing for the friendliest and the most hostile.
## The clock is paused, so the card waits for the frame instead of ageing.
func _stage_front_page(mode: String) -> void:
	const Headlines = preload("res://src/ui/headlines.gd")
	Headlines.set_table("event", {
		"com_gas_squeeze": {"freeze_the_tariff": {
			"friendly": "{{president}} shields pensioners from winter tariff rise",
			"neutral": "Household gas tariff frozen with state loan to utility",
			"hostile": "{{president}} puts winter bills on debt office tab",
		}},
		"rail_strike": {"concede": {"neutral": "Rail unions win pay deal after nine days off the tracks"}},
		"flood": {"rebuild": {"hostile": "Flood towns still wait for the money {{president}} promised"}},
	})
	var outlets: Array = _main._loader.outlets.get(String(_main._state.player_nation_id), [])
	if outlets.size() < 2:
		push_error("screenshot: --front-page needs two outlets")
		return
	var first := String(outlets[0].id)
	var last := String(outlets[outlets.size() - 1].id)
	var papers := [{"outlet": first, "tone": "friendly"}, {"outlet": last, "tone": "hostile"}]
	if mode == "one":
		papers = [{"outlet": first, "tone": "friendly"}, {"outlet": last, "tone": "moderate"}]
	var entry := {"kind": "event", "id": "com_gas_squeeze", "answer": "freeze_the_tariff", "severity": 3,
		"papers": papers, "also": [] if mode == "one" else [
			{"kind": "event", "id": "rail_strike", "answer": "concede", "outlet": first, "tone": "neutral"},
			{"kind": "event", "id": "flood", "answer": "rebuild", "outlet": last, "tone": "hostile"},
		]}
	_main._clock.paused = true
	_main._hud.front_page.show_entry(entry, _main._state, _main._loader, _main._clock)


## --empty-chest: the governing party's money set just under nothing through the sim's
## own writer, then a month, so Campaign.tick_month() stops what runs.
func _empty_the_chest() -> void:
	const PartyMoney = preload("res://src/sim/party_money.gd")
	const President = preload("res://src/sim/president.gd")
	var ns = _main._state.player()
	President.adjust_party_money_eur_m(ns, _main._loader, String(ns.incumbent_party_id),
		-0.5 - PartyMoney.money_eur_m(ns, _main._loader))
	_tick_months(1)
	_main._clock.paused = true
	_main._campaign_panel.mark_dirty()


## V5.3 B7, for --b7-cards / --b7-lapse: the three quiet cards and the called event, each
## staged through its own writer (assembly_news.gd, council_cards.gd, desk_cards.gd)
## on fixture registers -- the frame judges the cards, not the draw that brings them.
func _stage_b7() -> void:
	var state = _main._state
	var loader = _main._loader
	var ns = state.player()
	var DeskCards = preload("res://src/ui/desk_cards.gd")
	var ev = null
	for candidate in loader.events:
		if int(candidate.severity) == 1 and not bool(candidate.interrupt) and candidate.choices.size() > 1 and candidate.on_action == "":
			ev = candidate
			break
	ns.event_queue.clear()
	Events.announce(ns, ev, Events._absolute_month(int(state.year), int(state.month)), Events.region_names(ns, loader))
	var entry: Dictionary = ns.event_queue[0]
	entry["never_holds"] = true
	entry["arrived"] = Events._absolute_month(int(state.year), int(state.month))
	if _b7 == "lapse":
		entry["months_left"] = 1
		Events._tick_countdowns(state, ns, loader, Events._absolute_month(int(state.year), int(state.month)))
		DeskCards.card_events(_main, int(state.year), int(state.month), {String(ev.id): entry}, {})
	else:
		DeskCards.card_called(_main)
		ns.assembly_bills["frame_pmb"] = {"law_id": String(loader.laws[0].id), "months_left": 2, "backer_firm": "", "backer_chief": "", "endorse_bonus": 0.0}
		_main._assembly_news.announce()
		var org := "eu"
		var treaty = Orgs.proposal_by_id(loader, org, "cohesion_fund")
		state.orgs[org]["ratifying"] = {"proposal_id": treaty.id, "name": treaty.proposal_name, "sponsor": treaty.sponsor,
			"months_left": CouncilK.RATIFY_WINDOW_MONTHS, "nations": {state.player_nation_id: CouncilK.RATIFY_PENDING}}
		var p = Orgs.proposal_by_id(loader, org, "investment_floor")
		state.orgs[org]["pending"] = {"proposal_id": p.id, "name": p.proposal_name, "summary": p.summary, "org_id": org,
			"org_name": loader.orgs_by_id[org].name, "months_left": 3, "player_vote": Orgs.VOTE_ABSTAIN,
			"opened_year": state.year, "opened_month": state.month, "sponsor": p.sponsor, "player_swings": true}
		preload("res://src/ui/council_cards.gd").check(_main)
	_main._windows.close_all()
	_main._hud.inbox.slide_in()
	print("--b7-%s: event %s, %d inbox cards" % [_b7, String(ev.id), _main._hud.inbox.card_count()])

