# Changelog

What changed for a player, build by build, newest first. The format is
[Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/) and the versions are
[Semantic Versioning 2.0.0](https://semver.org/spec/v2.0.0.html): `0.<tier>.<block>`, and a
build handed to the author to play before its block closes is a pre-release of it,
`0.5.3-gate.1`, `0.5.3-gate.2`. Major version 0 means what SemVer says it means: anything
may change, and a save from an earlier build is refused, never converted. The tier names
in the headings are the design's (docs/tiers/); the engineering record behind each line,
with its measurements, is docs/history.md.

## [Unreleased]

The lines waiting for the next cut are the files in changelog.d/ (AGENTS.md, "Versions and
changelog"). `python tools/changelog.py notes` prints them as the cut will.

## [0.5.4] - 2026-12-16 (V5.4 the real network)

### Added

- A law with no size now says what it does to the balance a year.
- Adding units or a drawn line to the finance bill puts a note in the inbox with the vote date.

### Changed

- Gas and coal plants are now called power stations, so they no longer read as petrol stations.
- A station's local opposition reads in plain words, in approval points.
- A briefing's line about a bloc reads "Support from" that bloc.
- The Diplomacy entry opens on Organisations when a vote waits there.

### Fixed

- Negative figures on the finance bill, at its vote and on most other screens carry a true minus sign.
- The finance bill's spending list no longer says "% of GDP" over amounts that are all in euros.
- "Per head" stays on one line under a region's figures.
- The main menu's greyed Continue button no longer lets the map's place names show through.
- The campaign's empty meeting place now reads "Choose a region".
- A new game shows each country's real energy import figure from the first day, where Energy and Economy read 0% until the first month had passed.

## [0.5.4-gate.1] - 2026-12-16 (V5.4 closing kit)

### Added

- The Economy screen now shows what drives growth, month by month, and which part is yours.
- Economy now shows the European median beside your inequality (Gini) figure.
- While you draw a line, the sheet shows what it changes: the growth your lines will pay a year, when each section opens and whether that is before the election, and the trips that get shorter.
- While you place a power station, the map tints each of your regions by what its grid connection adds to the build cost, with the figure on the region.
- "Map details" opens a sheet beside the plate with a switch for each road, railway, waterway, river, lake, port and airport, and a new "Land cover" switch that tints the ground by forest, farmland, towns and bare rock.
- A line at the foot of the map credits the sources of the layers you have on.
- "New line" on a region's sheet: draw a railway or a high-speed line on the map. Click a city to start, add stops or steer the route, drag any point, and the game finds the way round water and under mountains.
- The line's sheet shows its length, what it crosses, its cost and when each section opens, and adds it to the finance bill.
- The Economy screen's header carries the button that starts or opens a finance bill, and each forecast says under its vote mark that it shows what happens if nothing changes.
- Each of the three charts continues into the future as a fan from today to the vote, with its two ends printed and the vote marked; a dashed line shows the trend growth is pulled toward and the structural rate unemployment is pulled toward.
- With a finance bill drafted or before the Assembly, each Economy chart draws where the bill moves its forecast by the vote, and says in words whether that is better or worse.
- Each tax and spending line in Finances says in a few words what it is.
- A New tax button in Finances lists every tax you could create, with what it is and what it would bring. It opens in the month of the finance bill.
- The Regions tab has a map lens for each need your nation tracks (hospital beds, pupils per teacher): the regions furthest behind are marked on the map, listed worst first with a Build here, and striped while a build there is under way.
- Zooming into the map now shows real relief, ridges and valleys, all the way down instead of a smear past zoom 8.
- Ordering a power station now opens a "New power station" sheet: a click on the map places it and shows the grid connection cost and local opposition there, and the sheet's button orders it.
- The map legend has a Network section with a switch for each kind of line, and a credit line for its sources.
- A finance bill that passes is listed under what your decisions did, with its largest changes.
- A bill that regulates a sector now says how much growth a year it costs, or gives back, next to the burden it sets.
- A section of a line you build now carries traffic once its works end: the trips it shortens between regions bring them closer to their markets, and from the following month a region it reaches grows a little faster.
- A line you build now adds to your country's growth for good once its sections open, more for the hours it saves between large cities; the regions it serves gain the most.
- The credits screen lists the photographs the portraits were made from, with their authors and licences.

### Changed

- On the Economy page the month's deficit stands on a plate with its change and its curve, and each figure about people and prices is read against what came before, a threshold or nothing at all, with its unit set smaller.
- A line that changes no trip between regions now says so, and the High-Speed Rail Spine's share is explained when it already pays for the growth.
- Building a hospital or a school now says how far the region will stand from the nation once it opens, counting the units already in the finance bill, on the sheet and under the pointer.
- If nothing can be ordered any more while a station is being placed, the pointer now says so.
- Negative figures on the power station sheet and its pointer now use a proper minus sign.
- National borders and coasts are drawn smoother when the map is zoomed out.
- The map's legend is a small plate again: just the layers, one line about the one you picked, and a "Map details" button.
- Rivers are drawn to scale: a river too narrow to see is a faint thin line, and a wide one is a solid stroke.
- Rivers too thin to draw to scale stay readable from afar.
- A project or regional fund that cannot be put in the finance bill now says why in full-size text beside the button, and how to free the slot.
- The top of the budget screen now shows the deficit and debt as figures, and what your changes do over two years as small charts.
- The two-year growth forecast range is shown to one decimal.
- The clock now says who stopped it and what starts it again, under the date: "Paused by you" with "Space to resume", or "Paused by the game" with what to answer or close first, which you can click to go to it.
- Answering or closing a decision no longer starts the clock again; it stays paused until you press play.
- Space and the speed keys also work while you are choosing a spot on the map.
- An event now opens its file, which shows who gains and who loses from each answer and what happens next.
- The inbox card of an event no longer answers it: it says what happens if you say nothing, and opens the file.
- The pause button only pauses now; a speed button or Space starts the clock again.
- Taking a queued finance bill out of the queue now says so, and names any projects that went with it.
- Build here on a region now opens a build sheet beside the map for a hospital or a school, with its price, its opening date, where the region stands against the nation and the figure it makes there, then sends it to the finance bill.
- The Economy screen is rebuilt on sheets: growth, unemployment and debt each draw their last year with today's figure on the line, then the growth causes open on one sentence saying where growth stands against its trend, then public finances, people and prices, and output by sector, with a door to the screen where each figure is moved.
- The forecast's range now narrows as the vote comes closer, and is the same as the Finances page's at two years.
- The Economy screen is lighter: a chart carries its title and its line, and today's figure stands on each line.
- From the first day the charts keep room for the past twelve months, so today stays in one place while the line grows towards it.
- The button on the Economy screen says whether it starts a finance bill or opens the one you have.
- On a wide enough screen, the line or tax you pick in Finances opens in a sheet beside the list, with the deficit, the debt, the balance and the two-year forecast; the list no longer moves.
- On a large screen the Finances sheet uses larger text.
- In Finances each line and tax is now its own bar, drawn to one scale across spending and revenue. Press a row to pick it, then drag its end to change its rate.
- While the inbox is open on a smaller screen, Finances shows the deficit, the debt, the balance and the two-year forecast in one low sheet over the list instead of five boxes.
- The card for a bill you table now says the day of the vote.
- While you choose where to build a hospital or a school, the map now shows which regions are furthest behind, and the pointer says where each one stands and when a build under way opens.
- The building sheet says how many units the finance bill already holds for the region and that a new order adds to them, and shows its sums in one money unit.
- The warning card about a region behind on a need now opens the Regions tab on that need, with the region selected; Build here on its row opens the register.
- Drawing a line, and right-clicking a country, now show a short how-to the first time only.
- Placing a power station says once to click the map; the production layer's key reads in percentages.
- The figures along the top bar no longer sit pressed against their captions.
- On the paper map, lakes are drawn in the same full strength as the rivers that enter them, instead of a half wash.
- Zoomed in close, wide rivers and estuaries show their true banks and islands.
- A click on the map no longer orders a power station at once, and a click outside your country no longer drops the order.
- While you place a station or draw a line, the sidebar answers: its tabs open over the sheet, and Inbox puts the sheet away.
- The map now draws the real roads, railways, rivers, lakes and waterways of Europe instead of straight lines between cities, with ports and airports from the nation zoom.
- The map zooms four times deeper, and the shaded relief fades to plain paper past the old limit.
- A law that regulates a sector costs much less growth than before: about half a point a year at most, where one rule on services could cost more than a point.
- A law you pass can be proposed again only after its waiting period.
- Distances between regions now follow the real roads, railways and ferries, so a region on a fast line counts as closer to its markets.
- State visits and campaign stops take fewer days: a journey takes one day for every eight hours by rail or road, so Rome is two days from Paris instead of four.
- Neighbouring countries whose trips a new line shortens gain a little growth too.
- In a saved game that holds the High-Speed Rail Spine, your lines pay only what they are worth above what the Spine pays, never both.
- A line's price now comes from published figures for each mode, so ordinary rail and motorways cost about half what they did, and tunnels are priced per kilometre of tunnel.
- Ordinary rail and motorways now go round steep ground instead of climbing it, so some routes are longer.
- Motorway tunnels cost more than before, and crossing the sea now always costs at least as much as a tunnel, so lines go round the sea more often.
- A line through mountains now reads its tunnels as the long tunnels they would be, not a string of short ones, so a mountain crossing costs more and takes longer to build, closer to the real ones.
- Region borders on the map follow a finer survey of Europe's coasts and frontiers, and a few regions that only met across a lake no longer count as neighbours.
- The Cyprus outline covers the whole island, as its region does, and Northern Cyprus is no longer outlined on its own.
- Rivers are drawn to their real width where it is known.
- The map's roads, railways, rivers, ports and airports are redrawn from rebuilt data, and the Rhone and the Dnipro now count as navigable water.
- The region panel counts the Oresund bridge, the Great Belt link and the Channel Tunnel as links by land, not by sea.

### Removed

- The Economy screen no longer opens on the GDP and growth tiles (the top strip shows both) or the term-long revenue and spending chart (the month's two bars and their gap replace it).
- The Economy screen no longer shows the structural unemployment floor line, the market-reach line for the regions, the named city beside a concentration of unrest, or the "points over its trend" figure in the growth sentence.
- The explanatory sentences on the finance bill's cards.
- Standing sentences that explained a screen are gone from the nation file, People, Energy, the council, bills, stations, units, the diary and elsewhere; the rules they carried now sit in a tooltip.
- The high-speed rail national work; draw high-speed lines instead.

### Fixed

- The term's programme now gives each goal its unit and its yearly cost.
- Under the chief of staff's line, the file that is pressing is now named.
- A subsidised firm's line says what the state pays a year, not a bare percentage.
- The wealth tax and the capital gains tax no longer list every group as paying them.
- Budget sliders move in small steps; type a figure for a big change.
- At small interface sizes, charts no longer lose grid lines, marker lines or an edge of an outline.
- On the Finances page, pressing Enter in a rate box now sets the rate and leaves the box.
- A click is no longer lost while a hint is showing under the pointer, on the Inbox and on every other button that has one.
- The Finances page now moves on to the new month even when the keyboard was left on one of its controls.
- The sheet on the Finances page no longer keeps a scroll bar it does not need.
- A line you are drawing is no longer dropped without asking when you press Build here or order a power station.
- While you place a building or a power station, the tag at the pointer now follows the new month, your clicks and the unit count without the mouse having to move.
- Ordering the same buildings again for a region now adds to the order already in the finance bill; the sheet says what the bill holds there and prices the whole order.
- Your country's outline stays visible where it follows a river or a canal.
- When the budget is voted down, its notice says which projects fell with it. Withdrawing it names them too.
- You now hear when your finance bill passes or fails.
- "Build here" on a region warning is greyed while a bill holds the month's slot, instead of doing nothing when pressed.
- A decision card stays in the inbox after you open it, until you have answered it or closed it yourself.
- The clock no longer starts by itself after a choice, an audience or the save screen.
- The clock pauses and resumes the same way everywhere.
- A speed you pick after a request arrives is no longer replaced by your old one.
- The diary no longer says a law in force will be available again.
- The diary calls a bill you drafted by its name, not by an internal code.
- An event's choices now say what they cost.
- Loading a game now warns when the current one has unsaved changes.
- Pause stops the clock even just after news arrives.
- On the Economy charts, the words "trend" and "structural" now stand at the far end of their dashed line from today's dot, so today's figure is not read as theirs.
- At small interface sizes, "if nothing changes" no longer runs its first two words together.
- Escape works while a hint is showing under the pointer; before, the first press only hid the hint and did nothing else.
- When your draft turns a deficit into a surplus, or the other way round, Finances says which of the two the earlier figure was.
- "Open the bill" in Finances, and a click on the finance bill in Parliament's order paper, open the bill itself: every change and project it holds, the Assembly's count, its vote date and Withdraw. Closing it returns to the tab you came from.
- In a region's sheet, the names of your sites are readable, with Go beside them.
- Drawing a line on a zoomed-out map, a click on a big city picks that city and not one of its suburbs.
- "New line" on a region's sheet now brings back a line you were drawing that waited behind a tab, with its stops kept.
- Backspace and Ctrl+Z while drawing a line now redraw the line and the price under the pointer at once, instead of showing a stop you had removed until the mouse moved.
- Drawing a line that is already in the finance bill is now said on the sheet, and its button stays shut, instead of the sheet closing as if it had been added.
- "New line" now counts the programmes in the finance bill as well as those building, so it is shut when no more can run at once, and the sheet says why as soon as a line is drawn past the most.
- What drives growth no longer lists a law's rules on business as your aid to firms; they have their own line, "Your rules on firms".
- The budget screen stutters less when a month closes.
- Loading a save brings back your inbox as it was.
- After a load, a decision you have not answered stops the clock before it runs out, as it did before the save.
- A line between two cities too close together to have any track between them is refused, where it used to cost nothing and take up a programme for thirty months.
- A line drawn back along the very track of one already in the finance bill is the same line, and is no longer paid for twice.
- A nation's outline on the map, the home mark included, now runs exactly along the edge of its regions instead of beside it.
- The island of Borkum is drawn as part of Germany, not the Netherlands.
- The credits screen in a downloaded build shows the full credits, not a two-line stand-in.
- Long titles and web links on the credits screen are no longer cut off at the right edge.

## [0.5.3-gate.5] - 2026-11-30 (V5.3 closing kit)

### Added

- Click your approval figure (or press H) for a card: the poll and its margin, where the causes pull opinion, the three largest causes with their last year, and a door to what you can change.
- Click a month on either chart, or use the arrow keys, to read what pulled opinion then.
- Each voter bloc's tile shows its change over six months and what pulls that bloc now.
- Take a change out, or discard them all, from the finance bill's review.
- The Books show a money scale over their bars: zero, half and a full bar, in billions. When the Books are one table, the taxes repeat it under their own heading.
- While another bill holds the month's slot, the budget can be queued, and the button says the month it divides in; a budget that creates or abolishes a tax cannot wait in the queue.
- Quit, Main Menu and closing the window ask first when the game has unsaved changes.
- A want about unrest, press freedom or the courts says where that figure stands today.

### Changed

- Clearer words on the approval card and in booking refusals.
- Percentages read the same way on every screen.
- Grey chart bars are lighter, so they stand out from the panel behind them.
- A yearly or one-off sum shown in green or red keeps its colour however small it is; only zero is left plain.
- The screen header is shorter: the line saying where you are is gone, and a cross closes a screen back to the map.
- The requests button by the clock is now a plain word with the number waiting in an amber badge.
- The Overview's middle is one picture: the polls on the left, the next vote and your programme goals on the right, each with its date, over one month axis.
- The Overview shows the files waiting for you beside the other items that want an answer, the majority as a margin over a strip of seats, and the people you watch, what the country wants and what your decisions did in three tiles.
- On the Presidency overview, the six-month approval change stays grey, neither good nor bad, until it is larger than two polls' margins; its tooltip says why.
- The Society screen now shows the last two years of polls beside where the causes pull, a chart of what pulled opinion each month with the votes marked, and the picked month's causes with doors to the screens that act on them.
- Every cause on the approval card now leads to the screen that acts on it, or says why none does.
- The finance bill's document shows the balance as four bars under one scale in billions, with deficits left of zero and surpluses right of it.
- A side's bar is cut into its changes when they all pull the same way and each is wide enough to see.
- The bill's changes are listed in two columns, spending and revenue, each with its sum; small changes fold into one row.
- The vote now reads verdict first, then the count and the seats, with the verbs under it.
- The finance bill's review opens as a document in the middle of the screen, with the whole bill on it: the totals, each change and who is for or against it, the balance step by step, and how the Assembly would divide.
- The clock stops while the finance bill's review is open, and goes on as it was when you close it.
- The finance bill's chart is titled "The balance, a year" and marks zero with a line: a deficit reaches left of it, a change that widens it steps left, and each step is signed as in the list of changes.
- When the books are in surplus, the finance bill says surplus instead of showing a negative deficit: on its review, beside the page, by name in its balance charts, and in the sentence at the top of the books.
- A small sum now reads in millions or thousands instead of zero, in the finance bill's changes, totals and balance chart, on a failing industry's card, in the yearly sums of the sectors timeline, and in a law's balance and the treasury line of a poll.
- In the finance bill's balance chart, changes under 50 million share one row; open it to see each one.
- The bill's spending and revenue totals show their size, and their captions say more or less.
- Dates inside sentences about the finance bill are written in full ("31 January").
- In the finance bill, who a change pleases or angers is listed after its arrow, without the words "for" and "against".
- The finance bill's vote forecast is headed "If the assembly voted today", and its date tag says "vote".
- On wide screens the Books' two columns are only as wide as their lines, and the spare width stays empty at the right.
- The Books head their figure columns, "% of GDP" over spending and "Rate" over taxes, and an index reads "index 100" instead of "100 (index)".
- On a 1080p screen with the inbox put away, the sector tabs now show three columns where all of them fit. Going from one sector tab to another keeps the same number of columns.
- Money shows its euro sign everywhere.
- A price range is written in one unit, and says "up to" when one end is nothing.
- Every sum of money now reads in billions, millions, thousands or euros as its size calls for, with its unit, so a small cost no longer shows as "0.0 bn".
- A poll's price is no longer coloured as bad news.
- A programme goal now shows as a ruler from the figure you started with to the goal, with the distance done and any slide the wrong way, in place of a percentage bar.
- The programme figure in the top bar shows the same ruler and its distance in words.
- With several goals running, the top bar shows one that is going the wrong way before the one with the nearest deadline.
- The monthly briefing gives the deficit or surplus to two decimals, as the other screens do.
- In the sidebar, a thin line replaces the "Domains" label.
- A programme goal reads as the distance covered since you chose it, and says when it has gone the wrong way, instead of a percentage.
- You give your word in an audience only on something you can do yourself: a bill, a post, a regional fund, a measure or a plant. Someone who wants a programme dropped or a figure moved can still be received, but there is no promise to make, and ending the audience with them costs nothing; refusing to receive them, or letting the request lapse, still does.
- Such an audience, and one you summoned yourself, opens straight on the conversation topics: no deal to strike, and no money is offered.
- A promise already given in a saved game on a programme or a figure is still judged as it was given.

### Removed

- The Overview's title, its "The term" heading and the sentence under it.
- The Overview's "requests waiting" count and its button to the oldest request.
- The Overview's "Majority government" and "Minority government" words: the seat margin says it, and a tag marks a cohabitation.
- The Society screen's list of what the country is thinking about and its approval chart for each bloc.

### Fixed

- Health Service Reform and tuition fee abolition now say that their cost adds to the deficit.
- Programme offers that change a budget line or a tax now give the figure.
- What a person wants from press freedom, the courts or unrest is written in words, with their own level, instead of a made-up "above 0.0".
- A region fund, a company's aid or a process priced under a tenth of a billion now reads in millions instead of zero or "No cost to the treasury".
- A door about unrest now lands on what calms the street.
- Each list in the bill's document adds up to its sum: the bill already before the Assembly, and what the changes miss together, are lines of their own.
- The page's scroll bar no longer draws across the finance bill's review.
- A remove mark picked with the keyboard has the same focus ring as every other button.
- The books' balance column and an open row's balance show a small sum in millions or thousands instead of zero.
- The finance bill's balance chart no longer cuts a change's figures short.
- Beside the books, who a change is for or who pays it names the first three and counts the rest, and a long refusal on the folded bill takes a second line instead of being cut.
- A long change name in the finance bill no longer shortens the deficit chart's bars. The name wraps onto a second line and is never cut.
- The deficit chart's figures stay inside the chart, a large surplus included.
- A deficit under half a billion keeps a decimal or reads in millions instead of "0 bn", and a sum of a few hundred euros reads in euros instead of "0 k".
- In the bill's document, hovering "+2" beside who a change is for lists every group.
- A bill that cannot be tabled yet is shown in the same colour in the side panel as on the folded bar.
- In the bill's side panel, figures stay on the same line as their units, and the list of changes ends between two rows.
- In the Books table, the list of who pays a tax no longer touches its rate.
- The sidebar's count now sits in the middle of its circle.
- A job figure such as "55 856", or the "1 000" in a sector's measure, no longer breaks across two lines.
- Dates inside a sentence now read in full ("any free day until 31 March 2026", "due to close by March 2027") in the Diary, audiences, deals, visits, the council, the roster, the inbox, the programme and the region fund.
- A long title in the Folder's list now takes a second line instead of being cut off.
- A budget surplus is now called a surplus instead of a negative deficit.
- "Start the fund" is greyed before you press it, with the reason, while another bill holds the slot.
- A request put to you again after a call keeps its page instead of reading "Answered".
- After a counter offer, the audience gives your word the same date as the Diary.
- The effect of a decision is dated by the month it was taken.
- Cutting a budget line says who the cut pleases and angers.
- One step of a tax rate is counted in points, not percent.
- What an office delivers sits under what it holds, no longer under "Wants now".
- Every choice on a decision page keeps its title.
- The sentences describing a programme goal about approval use the poll figures, not the exact ones.
- A budget that could not be tabled, such as a rate outside its range, can no longer be queued; the button says why.
- Dates in booking refusals now read like the rest of the game.

## [0.5.3-gate.4] - 2026-11-28 (V5.3 G3: sheets on glass)

### Added

- A law's sheet shows the vote in full with the seats needed to pass, and what the law does to each bloc as a chart.
- You can ask to see someone of your nation yourself: pick them in the Diary, click a free day, and they come. One a month, and the same person not again for eight months; cancelling before the day gives the chance back.
- A Glass setting turns the frosted blur off for solid panels.
- A booking you just made flashes in your colour and keeps a check mark.
- "The public account" fold on the Sectors overview shows a chevron that turns when it opens.
- A thin line now divides the top bar's figures.
- A top bar figure that has not moved says "= steady" instead of showing nothing.
- Inflation in the top bar now has its own 18-month curve.
- Beside the Register, the finance bill shows a dashed place where the programme would land.
- A chevron at the end of the folded finance bill puts the inbox away and shows the whole bill.
- With no programme building, the Building screen offers a button to the Register.
- On the relations, trade and coercion layers the legend explains the dark fill on your own country.
- When you book an audience, the diary says which days the person can see you.
- A Programmes tab under Finances follows each building programme: its months, the money paid and still to pay, its opening date, the Union's envelope, and an overrun question with its answers.
- A region far behind the nation on schools or hospitals now arrives as an inbox card; its Open shows the Register on that region with the answers: build here, or leave it.
- The Register marks the regions in the warning band, names the blocs a programme pleases, and says what the Union would pay.
- A Register tab under Finances, beside Public Works: pick a kind of public building, how many and where, see each region now and once built, the price range, the bill a year and the opening date, then put it in the finance bill.
- A region's sheet has a Build here button that opens the Register on that region.
- Each figure on the top bar says whether it got better or worse over six months, and carries a small curve of its last eighteen months.

### Changed

- The Bills tab sorts the laws onto shelves by subject, each with its count, and a search finds a law on any shelf.
- Each law's row shows its summary and the vote at a glance, with the seats for and against.
- A law the Assembly cannot take now stays on its shelf and says why on its row.
- The order paper is always on the Bills tab, with the rule that one law goes to the Assembly each month.
- The law's main button names the month it would be voted in.
- The Diary is a month page: each day shows what it holds, a trip's travel days form one band, three counters sit over the month, and next month's dates are named under it.
- The people who want to see you sit beside the calendar, each ringed by the time left to answer; their file sets the four answers side by side with what each costs.
- To book an audience, press See them on the person's file (or Go in the inbox), then click any free day on the calendar.
- Only the days you can actually book are tinted; a taken day says why when you click it.
- Visits, laws and reshuffles are booked behind one "Book an act" button in the Diary.
- The Books page's draft now sits in a tray: each change on one scale from today to the draft, with its money and a way to take it out, the deficit before and after, how the Assembly would vote, and one button to table the bill.
- Figure tiles and the cards that hold more than a figure keep their text a little way in from the edge.
- The glow around the main button is an even halo on every side, and it is no longer cut where a button sits on the edge of the Bills lists.
- The subject chips on Bills use a lighter label.
- On Bills, the picked law's highlight runs under its whole row, and its name and summary line up.
- A new look: panels are solid dark sheets with rounded corners and a soft shadow, with no outlines.
- The sidebar, the top strips and the day ribbon are frosted glass over the blurred map.
- Buttons are filled surfaces in a few fixed widths, so a row of buttons lines up; the main action of a screen is filled with your nation's colour.
- Tooltips are rounded popovers, and the red for bad news is a little brighter so it reads better.
- The Diary's month is drawn as tiles: whole weeks with the neighbouring months' days, today's date in a filled disc, appointments as small cards with the person's face.
- A state visit's trip reads as one capsule per week, its legs named ("to ...", "back") and the meeting day as a pill; pointing at any day of it lights the whole trip.
- While you pick a day for someone, each free day carries a "See ..." place to click, and a day the diary cannot give says why.
- In the people column, the armed "See them" is the screen's main button, the four answers share one button size, and on a request's last day its ring turns red and says "today".
- A counter-offer on a price ask or a plant closure is now an answer like the others: its button stands at the left, and its shares, cost, who it pleases and angers, and its chance sit at the right in the same places as the other answers.
- The Sectors overview opens on a timeline of everything under way in the economy (negotiations, plant closures, rescues, failing firms, takeover bids, sector programmes), each on a bar to its end, the ones waiting on you first with the last day to answer.
- Picking a row on the Sectors timeline opens it in a side sheet beside the list, with the firm's face, its figures and the answers it asks; a decision that arrives opens there on its own, and a row you answered stays until another decision waits.
- Each answer on the side sheet is one row: its button, its price, who it pleases and who it angers, and what follows; the chance a counter is accepted is drawn as a range from 0 to 100.
- Each sector is a door at the top of the overview: its verdict, how many decisions wait, its output and trend, a small curve, and a way into its tab.
- Prices on the Sectors screens read in plain ink with their minus sign; amber is kept for what waits on you, with its date.
- A firm's verbs, its bills and its standing (state share, subsidy, chair) are on its sector tab's firm sheet; the head figures sit on tiles and every firm verb is one size with its cost under it.
- Parliament's Majority page lays out the chamber large, with the seats you can lose and the seats a censure lacks drawn as two bars beside it, and the parties each in their own colour.
- Parliament's Bills page shows each law's path through the Assembly, the upper house and the court as steps, the Assembly's vote as a chamber in green and red, and the order paper on one slim line.
- A party wears the same colour everywhere, and never the colour of your own nation.
- On the Bills page each step of a law's path states its verdict with a tick or a warning triangle, the step that would kill the law is outlined in red, and the court's step shows what the law reaches against what the court allows.
- The order paper marks only the bill before the Assembly with its date, and the next free place is a dashed place saying "Free".
- Dates in sentences read as "on 31 January", and on slim lines as "31 Jan".
- On the Diary, Finances and Sectors pages, the scroll bar now stands in the thin gap beside the page instead of narrowing it, so the page keeps its edges when it scrolls.
- A right click selects its row and brings that row's verbs into view where they already live: a bill's sheet, a firm's sheet, a person's line. The keyboard stays where it was, so Space still pauses.
- A right click on a queued bill shows its moves under the order paper's four places, with the reason when a move is not possible; they stay with that bill when the queue moves on.
- Calling a firm's chief and showing the firm on the map are now on the firm's sheet.
- The Sectors overview shows the shape of the economy: each sector's share of output, its growth against the economy, and a card per sector with its output, jobs, an 18-month curve, its biggest employers and a way into its tab; a click on a sector's dot opens its tab too.
- On a wide screen the Books page puts Spending beside Revenue, so the whole budget is in view.
- Public works, the region register and the bill sheet in Parliament end under their content, so the map shows below them on large screens instead of empty panels.
- The Register screen reads as one table: each region sits on the chart's axis with its figure, and its units are set on its own row.
- The programme's facts (what, where, the money, when it opens, what can go wrong) sit on their own sheet beside the regions.
- A programme's running cost wears the colour of the spending line it lands on.
- In the budget table every row name reads the same, open or at vote, and "Withdraw the bill" is a quiet button like its neighbours.
- The Building screen lays programmes on a year timeline, with what is paid and the months built on each.
- An overrun ask shows its three answers side by side, each with its figure, the units it keeps and the same small timeline.
- The overrun's share of the year's bill is outlined rather than coloured, and the running cost wears its spending line's colour.
- On the Building timeline, an overrun ask is marked on the date it must be answered by, and each answer's small timeline names its start and its opening.
- Public works is a calendar: every work is a bar on a timeline of years with today and the end of your term on it, the works' bill by year under it, and the picked work's figures, who it pleases and angers, and its Start beside it.
- Cancelling a public work asks for a confirmation first.
- The Books page is one table, spending then revenue: every line and tax has its own bar on one money scale, and dragging the end of the bar sets it; the open line still takes an exact figure.
- The finance bill is a column at the right that stays on every Finances tab, with the deficit walked change by change from today to the bill, who each change is for or who pays it, and how the Assembly would divide.
- While the inbox is open, the finance bill's column folds to a few lines so the table keeps its width.
- Only the screen's next step is a filled button: on Register it is "Put it in the finance bill", and the bill's own button is plain there.
- On an amendment, the deficit walk shows the bill already before the Assembly as its own first step, and the bill's column scrolls its changes so its buttons stay on screen.
- On a wide screen, a sector's page lays three columns: its figures and majors, what it makes, and the selected firm.
- The top bar shows this month's deficit or surplus in euros, named in words, instead of a signed share of GDP.
- The top bar shows growth with the economy's size beside it, and unrest and your majority as gauges against the line that matters (strikes, a majority).
- The sidebar, the figures along the top and the time bar float as three frosted glass panes over the map, with the map showing in the gaps between them.
- An open screen fills the space between the panes, and makes room beside the inbox rather than hiding under it; its tabs sit in a rounded switch at the top of the screen, next to where you are.
- Save, Menu, Back and Forward sit in the top pane beside the figures.
- The open domain in the sidebar is marked with a bar in your nation's colour, and a count waiting there is a solid amber pill.
- Panels sit on dark sheets with a faint edge and a small shadow; the inbox is a little narrower.
- The date in the time bar reads in full, like "Thu 1 January 2026", and the next vote as a month and year.
- A person who asks to see you can be received on any free day of your diary from tomorrow until the end of the month they need an answer by, not only on two days they picked.
- The diary no longer puts a face on each day a person can be seen: the days are tinted, and a click on one lists who you can receive, with their party.
- Voting a programme of new schools or hospitals now wins some favour with the groups who care about them, and voting to close them costs it.
- A month in which a region is flagged as far behind the nation on schools or hospitals no longer counts as a quiet month, so the game does not add an event of its own.

### Removed

- The goal tiles and their "What moves it" list are gone from the Bills tab.
- The Sectors overview no longer has its own "In progress" and "Failing firms" lists, nor a firm card under the side sheet; both lists are rows on the timeline.
- The small menu a right click opened is gone.
- The Sectors overview no longer lists every firm under each sector, nor the sector programme rows; a firm's verbs are on its sector's tab, and a sector's regulation now reads on its card.
- The 130 % text size.
- The two stacked bars of revenue and spending on the Books page; the bars on each row replace them.
- The 115 % text size; a saved 115 % reads as 100 %.

### Fixed

- The finance bill's vote showed a code instead of its name in the title bar.
- A poll's next date reads "January 2027", and so do the dates inside the deal and request sentences.
- On Bills, the picked law is one highlight with no second box round its name, the highlight follows a new pick, and the list keeps its old spacing.
- The roster's due, answer-by and vacant-since dates read "January 2027".
- Opening a firm or a fold in the Sectors side column keeps the keyboard focus on what you pressed.
- Opening "Poll it" or "Address the nation" no longer paints the button like the main action.
- The chief's remark now sits inside the top bar instead of covering the inbox column's header.
- Public works: the years under the timelines no longer run into each other, "today" stays clear of the end of your term, and a work's opening date is no longer cut off at larger text sizes.
- Parliament: no more blank band under the Assembly's seats at larger text sizes.
- An overrun ask now gives the last month you can answer it in, not the month it is paid.
- With several overrun asks, each year's bill names its programme, and a programme of many units no longer pushes its answers off the screen.
- The map layer buttons no longer sit over Spain and Portugal, so a click on those countries opens them instead of changing the map's colours.
- Clicking a button no longer flashes it in your nation's colour; only a chosen option and the running clock speed stay filled.
- The construction register and its building list fill the screen without a scroll bar.
- An open fold or a picked firm stays readable under a yellow national colour.
- The time bar's timeline sits level again, and the clock no longer pushes it sideways while the clock is held.
- A picked firm's name, and an open fold, now sit on a raised ground.
- Booking a visit from a nation scrolls the diary down to its Book button.
- The nation can be addressed once a month, whatever the bill; the address panel shows the date of the last one.

## [0.5.3-gate.3] - 2026-11-17 (V5.3 rework 2 and the void pass)

### Added

- The Finances screen's autumn lines (creating and abolishing a tax) now read in French.
- More of the Finances screen reads in French: the "of which" breakdowns, the share moves between sectors, and the inequality line.
- The Finances screen (the books, the line editor, the bill's footer and its sheet) now reads in French when the game is in French.
- The firm sheet and the sector programme on the Sectors screen read in French when the game is in French.
- French glossary: every term and its explanation now read in French when the game is in French.
- The names of the 60 traded goods, the debt and GDP figures on the strip, and the Table a bill button now read in French.
- The Majority tab (government type, censure, dissolution, amendment and election rules, partners, the second chamber and the court) and the People tab's Dismiss, Government, The bench and Activists now read in French.
- The People screen (roster groups, government offices, the See them and fill-an-office buttons) now reads in French.
- Tax names, budget domains, power-station kinds and the Sectors and Finances leftover lines now read in French, and billions of euros are written Md€ everywhere.
- The Regions screen (its map chips, region sheet, development fund and region list) now reads in French.
- The Sectors screen reads in French when the game is in French.
- Regional figures in the four playable nations now ask for a development fund in their own region.
- A corner of the main menu shows which build you are playing.
- The Bills tab can be narrowed to one shelf of the statute book (taxes, work, housing and ten more, each with its count) and searched by words from a law's name or summary.
- A Books tab opens the Finances domain: one sentence for what comes in, what goes out, the deficit and the debt, the two-year ranges, and the books drawn to one scale, revenue by kind of tax on the left and spending by line on the right, the deficit standing as the part of spending above revenue. Small taxes fold into one line, and what no row sets says so.
- Finances now has a bill sheet you open before tabling: it lists only the rows you changed with their before and after, what each does to the books a year and who it pleases or angers, the spending, revenue and deficit totals, how the Assembly would divide, and where the system allows it, a forced passage with the censure it would meet. Table and Withdraw are on the sheet too.
- In your country's autumn month the Books page lets you put a tax that is not in force into the autumn finance bill, or abolish one that is, from its row. The sheet and the footer name each creation and abolition and price it with the rest of the bill, and a creation or abolition already at vote is locked.
- Under "Other revenue" and "Other spending", a line names the parts the player did not set (the Union, deployments, subsidies, investment, public works, regional aid, plant rescues, energy, tariffs, dividends) and opens to their figures.
- The Bills page opens on the goals you are judged on (the deficit, unemployment, a bloc, your promises) and lists what would move the one you pick, best first, with whether the Assembly would pass it and, greyed, why something cannot be tabled now; the old list of laws is one press away.
- an Interface size setting beside Text size: Auto, 100 %, 90 %, 80 % or 75 %.
- On the Majority tab, a governing party's name opens its offices in People; a party holding none says so.
- The Bills tab shows an order paper while a bill is before the Assembly: this month's vote and up to three bills queued behind it, each with the day it is voted. Drag a queued bill to reorder it, or right-click it to move it or take it out.
- While a bill is before the Assembly, a law's page offers to queue it for the next free month, and says why it cannot be proposed meanwhile. Right-clicking a law in the list offers the same choices.
- Chips and a search box pick a group of people (the government, party leaders, regions, the press, unions, the bench, activists, abroad).
- The government is the roster's first group, one row per office with the party that holds it, what it delivers and how loyal the party is; a vacant office says it counts half until you fill it.
- A row's verbs sit under it and on a right click: see someone who asked on their first free day, call them, and on an office fill it, give it to another party or dismiss it; a verb you cannot use is greyed with the reason.
- The programme's file lists how past terms' programmes ended, and the Presidency page's programme lane carries the same record in its tooltip.
- Each sector tab has a firm sheet beside it: the firm, its jobs and worth, a plant closure with its answers, and the verbs the State can use on it.
- State aid now says what it costs per job a year and as a share of a tax point, and how many jobs it gains at the firm and costs its rivals, before you grant it.
- A plant closure says how much unemployment rises in its region when the plant shuts.
- A sector programme is chosen on a slider or by typing its price, and goes into the finance bill to be voted at the end of the month.
- Right-click a firm to see its verbs with their prices, call its chief, or show it on the map.
- A Sectors section with one tab each for agriculture, industry and services: how each sector is doing against the nation, what it makes good by good (price over the year, trade this month, which major makes it), and its major firms.
- A sector tab with something waiting on you shows an hourglass and a count, and its row opens the firm where you answer it.
- Opening Regions now frames your country on the map beside a narrower panel, each region tinted by its jobless rate against the nation with the figure printed on it; chips switch the map to output per head or the last year's change.
- Clicking one of your regions on the map opens its sheet, and the open region is outlined.
- An opened region shows its jobless change over the last year against the nation's, who speaks for it and what their voice is worth if you fund it, where unrest would land and how many people left.
- The development fund's preview now says what the other regions lose and names the figure who would speak for you.
- After you answer a decision, its page lists what is still on your desk, each one a button that opens it.
- An Agenda with no programme for the term offers a way to plan the campaign.
- France, Germany, Britain and Poland now levy the taxes they really levy, at their real rates, with fifteen new kinds such as fuel duty, carbon tax and inheritance tax that you can see and move in the Tax Code.
- A plant closure raises unemployment in its own region, and the rise fades over a few years.
- A regional figure who wanted a development fund now speaks up for the government once when one opens in their region, a boost among workers and students that fades over about two years.

### Changed

- A decision's buttons carry a short label of their own, and the full wording heads each choice.
- In French, unrest is now called "Tensions" in the interface, the same word as its glossary entry.
- Loading a game rebuilds the whole screen from the save, so nothing of the game you left (a picked line, an open question, a half-typed search, a map view) carries over. A load takes about a second longer, and lands on the map.
- Continue and Load from the main menu start straight in the saved game instead of building a new game first.
- A sector programme you cannot table now says why in the game's own words.
- The Assembly's seats are no longer drawn on the Bills tab; point at a vote's forecast bar to see them by party.
- On the Books tab, a tax or a spending line opens where you click its name: a slider, a box for the exact figure (a fuel duty of 0.67 shows as 0.67), what the move books a year and who it is for, and every change you make joins one draft that the footer tables as the month's finance bill, or adds to a bill already before the Assembly.
- A tax already in the bill before the Assembly shows where it is going and is locked until the bill is withdrawn, and the footer can open or withdraw that bill.
- A tax row or a spending line in the goal panel now opens that row on the Books tab.
- A spending row of the Books now opens its sectors under its slider: a bar for each sector, why a slipping one slips, one "Raise to" button that moves the slider, and the move of a share between two sectors.
- A share move takes effect at once: the footer says so ("Apply the moves"), and beside a bill it adds how many moves apply now and when the rest is voted. A bill the Assembly refuses no longer takes the move back, and its card says so.
- A line with a slipping sector is marked "(!)" on its closed row, and the briefing, the Agenda and the polling page now open the Books where they opened the Budget.
- The B key opens the Books.
- Dispatches is now the Folder: one list of what waits for your answer, everything decided (the clock's own answers too) and the news, with the chosen item's page beside it.
- Answering on the Folder never stops the clock.
- The chief of staff's monthly card is gone; clicking his face opens the Presidency page, which carries his read, his mood, what is also due this month and what your choices did.
- The inbox keeps decisions and requests; news is one line, "News: N", that counts what landed since you last read it and opens it in the Folder.
- After you answer a decision, the inbox stays over your tab while a request still waits.
- The chief of staff no longer stops the game at the start of each month: his first priority sits beside "requests waiting" at the top of the screen, and his remark shows under it for a few seconds when he has something new to say.
- Click the chief to open his monthly briefing; the game pauses only while you read it.
- The briefing lists only real priorities; a quiet month names just the next election.
- The month's consequence and sector notes always arrive in the inbox.
- on a desk monitor larger than 1080p, the interface now keeps its 1080p size by default and the extra room goes to the map, instead of everything being drawn bigger; a dense laptop screen keeps the larger interface.
- A law's page now shows what it does, its price with each bloc and the polls you can commission, and Propose puts it to the vote at once instead of opening a second window first.
- Pointing at a vote's forecast bar shows the for, against and undecided counts above the Assembly's seats.
- The Politics tab is gone. The government's seats, majority, censure, Article 49.3, partners and opposition, and "How this republic works" now sit in Parliament's new Majority tab, beside Bills.
- Dissolve has one home, the Majority tab; Bills no longer carries a second one.
- A briefing about your majority opens the Majority tab; one about a minister's office opens the office rows in People, where you reshuffle.
- The Legislature tab is now called Bills.
- The People tab is one roster sorted by who needs you: a request waiting, a promise falling due, a grudge turning hostile, then everyone else by standing; each row says what they hold, how they feel, what they want now, what you owe them and how well you know them.
- The Presidency's overview is one page: your chief of staff's read with a Go on each priority, then the term drawn as a timeline from the past year to the next vote, with your approval, each programme goal against its target and its deadline, and the majority.
- What used to be pinned in the Outliner now sits on the overview page under "Open now"; the Outliner tab is gone.
- The term's programme is now chosen on its own file in the Folder: the offer by group on the left, the chosen entry's text and its Choose on the right.
- The Agenda tab is gone; the Agenda keeps the Diary, and a running programme is followed on its lane on the Presidency page.
- Pressing play before choosing a programme opens its file in the Folder, once.
- After you choose, the file shows the programme you booked and says the clock runs again, with a way to its lane.
- Closing the programme's inbox card no longer hides the offer: its file stays in the Folder until you choose or the clock runs past the term's start.
- Mid-term with no programme, the Presidency page's programme lane says when the next one can be chosen and opens the campaign.
- Going to a running programme from the chief's read now lands on its lane, focused.
- The Industry section is now the Sectors overview; its programmes and firm verbs are where they were.
- The Territory domain is now called Regions, and its regions are listed worst first.
- A short page is now a panel as tall as its content over the map, instead of a full-height page with empty space below.
- The Agenda, Diplomacy and Energy pages are narrower, so the map shows beside them.
- A figure now sits next to its label instead of at the far right edge of a wide page.
- The audience is rebuilt as three cards, Grant, Counter and Refuse, where Counter offers your word for a later date picked to the day, a struck deal opens a short conversation, and Refuse ends the meeting showing what it cost.
- Taking a visitor's money now also gives them your word as Grant does, the other answers wait until you take or leave it, and the chance of it being found out is read up to the next vote.
- The top bar is now a three-month horizon showing your bookings and what falls due, with pause and speed buttons as icons beside the date, and each figure shows which way it moved; approval moves to your portrait card.
- The monthly briefing is now a folder that lists the month's decisions, and clicking an event or request in the inbox opens it as a page with each choice's effects on its card.
- Commit on the Budget or the Tax Code now tables a finance bill that the Assembly votes on at the month's end, and the Tax Code lets you withdraw it before the vote.
- If a person refuses your counter-offer of a later date, you are no longer bound to anything; it only costs one of the audience's attempts.
- Every window that dims the game now also blurs it.
- Saves from earlier builds no longer load.
- Each tax's slider in the Tax Code now stops at the lowest rate that tax allows, and a finance bill that would move a rate outside its range is refused instead of landing.
- A sector programme and a regional development fund now go into the finance bill: they are voted at the end of the month and start only if it passes.
- State aid to a firm is priced by the firm, a share of its payroll a year: a subsidy or a rescue now costs millions a year, not billions, and its growth follows the money.
- Aid to a small firm earns a political credit in proportion to its jobs.
- Plant closures are rarer and larger, thousands of jobs each.
- A request whose wish you already met while it waited (a fund opened in the region, say) now closes without costing you the person's goodwill, instead of counting as a refusal.
- Someone you turned down about a post or a regional fund no longer comes back with the same request until that post or fund changes hands.

### Removed

- The Tax Code tab and its X key; the tax rates are set on the Books tab, and the income brackets are a setting of the income tax's row.
- The Budget tab. Its levers, its Commit and Revert, its table and the revenue-against-spending history chart are gone; the Books rows and footer replace them.
- The "Monthly briefing" option in the settings.
- The "Who matters now" cards at the top of People; their order is now the roster's.
- The overview's four small charts and its "moving" column; the approval line now lives on the term's timeline.
- The Commodities tab. Its goods are listed in the sector tabs, and a good short of demand is marked there.
- The recipe list of what makes what.
- The sector priority, the share-of-output chart and the reach and named-jobs rows are gone from the regions screen.
- You can no longer propose a tax of your own from the Tax Code.
- The audience screen no longer offers Argue, Pressure or a lie.

### Fixed

- Smaller firms no longer repeat a word in their names, and in the four playable nations their names fit their sector.
- The largest service firms below the majors no longer all employ exactly 25 000 people.
- Six districts, among them a Paris quarter listed as the city of "Gare", are no longer shown as cities.
- Firms of the nations you do not play no longer carry a word of another sector in their names.
- the 'Dotted words explain themselves' note no longer comes back after you load a save once you have read it.
- A tax abolished or created while the finance bill's sheet is open now shows on the sheet before you table it.
- Clicking "Abolish this tax" updates the row at once, and a second click no longer takes the abolition back.
- A tax already in force at 0 % that a bill raises no longer reads as a new tax.
- After loading another nation's game, the Regions tab tints that nation's regions on the map and a click on one opens it.
- A capital that sits inside another region is no longer painted with both regions' tints.
- Clicking a city on the map opens it without the map jumping back to your own country.
- Loading a game with the Regions tab open frames the loaded country, and "All regions" after a city frames it again.
- A region opened from its inbox card stays centred instead of the map jumping back to the whole country.
- The Regions map's measure goes back to unemployment after a load instead of keeping a measure the save cannot show.
- The goods table's trade column says its figure is the yearly pace of this month's trade.
- A goods filter on a good that left the table no longer empties it.
- The programme slider keeps its drag, keeps the keyboard focus on a step, shows the price and the programme's name live while you drag, and a click that moves nothing picks nothing.
- "Put it in the finance bill" says why it is unavailable while a programme already runs.
- Loading a game clears the sector tabs' filter, chosen firm and programme pick from the game you left.
- When the chief of staff speaks after another voice, his line is no longer cut and his words are back on screen while he talks.
- The chief of staff's note in the title bar updates after any decision you take, including in an audience or putting a programme in the finance bill, and shows the loaded game's note right after a load.
- Loading a game no longer puts a note from the game you left into the new inbox.
- The Save/Load window no longer cuts off a saved game's Delete button when the list scrolls, in French at a larger text size.
- Save names show in full and exactly as typed, never translated.
- When you amend a finance bill, the sheet's spending, revenue and deficit now count the whole bill the Assembly will vote on, the same bill its seat forecast is for.
- On an amended finance bill, the Books deficit line and the two-year ranges now count the whole bill, as the sheet and the footer do.
- In French, the glossary tooltip lines "Your value" and "See also" are translated, and the A-Z bar files an accented word under its plain letter (Économie under E).
- A summit conversation keeps its effects whatever language its answers are read in.
- At larger text sizes the programme list names one welcoming group and a count, so the entry's text keeps its room beside it.
- The political support shown for state aid now matches what a small firm actually earns you.
- The development fund's preview no longer runs off the side of the regions panel.
- The figures printed on the regions map are larger, bold and on a dark backing, so roads and city markers no longer hide them.
- Starting a regional fund now says on the region's sheet that it is in the finance bill and when the bill is voted, and the button cannot be pressed twice.
- A region whose fund already runs no longer promises that its figure will speak for you when a fund opens.
- The scroll bar no longer sits flush against the text of a scrolled panel; there is a small clear gap between them in every panel.
- A region's own figures (its sheet, the table, the map tint, the fund strip) now include a closed plant's rise in unemployment, as the closure card says.
- Rescuing a failing firm now shows the political credit it will actually earn.

## [0.5.3-gate.2] - 2026-11-10 (V5.3 a + b)

### Added

- Before you commit, each spending lever and tax rate shows its effect on the balance in billions a year, and the Budget table has a "change" column.
- You can counter a price ask by 5, 10 or 15 percent, or counter a closing plant's buyer, with the odds of acceptance shown as a range, but the other side may walk away, and an inbox card tells you if a bill you then pass on that firm starts nothing.
- Struggling firms now announce plant closures, and you can let the plant close, look for a buyer, or rescue it for a fixed term priced on its jobs, while the firm's chief asks to see you and a running rescue shows on the Industry tab and in the Budget.
- Each spending line on the Budget opens to show its sectors, such as hospitals and primary care, with each sector's share and a figure, and you can move a share of the line from one sector to another at no cost.
- Sector figures now drift each month with money and need, and a slipping sector is marked on the Budget with its reason and a trend line, reaches you in the briefing, and offers a raise or a share move to fix it.
- When your worst-off region falls well behind the nation, an inbox card that does not stop the clock points you to it, and its page names its one problem and offers a regional development fund of 1 to 3 percent of the region's output a year, with its cost, who it pleases or angers and its effect on local unemployment shown before you start it and tracked while it runs.
- You can put one sector first in a region, which lowers that region's unemployment at the other regions' expense for 36 months, renewable once.
- On an open bill you can pick its size on the nine laws that have one, address the nation to sway the vote, and commission a poll at three price tiers whose result arrives as a card on its day, and the Assembly forecast now counts the bill's size and your address.
- In a month where nothing else happens, someone asks to see you or a minor event arrives, and inbox cards that do not stop the clock point you to a backbench bill awaiting your stand, a treaty to ratify, or a council vote yours can swing.
- The front page now arrives with a short headline sting, which plays quieter when it starts over a voice line.
- The inbox's notes have a "Clear all" button.

### Changed

- The Industry tab is rebuilt around an In progress list and three sector cards showing output, jobs and trend against the nation, with one Act button per firm whose options show their cost, who they please or anger, why one is greyed, and a confirmation before a break-up.
- Taking a stake, nationalising (now also a firm the state already part-owns), breaking up or privatising a firm no longer happens at once: it runs over months in stages, shows its price range first, can be stopped, and asks you one question at its key stage.
- An audience is now a deal that shows what the person wants and what they give, votes on a bill or their silence, with the cost of each answer shown before you choose.
- A request now shows as a chip on each day it offers in the Diary, and a click books that day, replacing the side column and dragging.
- People now start the game warm or wary toward you depending on how far their party's ideas are from yours, and a person's card shows rapport and loyalty as a number from -100 to +100.
- Poland, Czechia and Bosnia and Herzegovina now start under the government their scenario names instead of one built around the largest party.
- France, Germany, Britain and Poland now have four or five firms of realistic size per sector, with new company chiefs who have voices and portraits, and a break-up is offered only on a firm that is large within its sector.
- Britain's regions now differ in output and unemployment instead of all reading the same.
- A word a minister gives on your behalf is now kept far more often, depending on your cabinet's strength and loyalty, and the person does not ask again about it for a while.
- Animations are easier to notice: figures roll more slowly, colour flashes last longer, and new inbox cards are tinted as they arrive.
- Saves from earlier builds no longer load.

### Fixed

- The Economy panel's headline now labels GDP and growth, and its budget balance matches the top bar.
- Leaders shown on the map, in Diplomacy, the People list, your portrait card, visits, audiences and summits are now whoever holds the office, not the person from the start of the game.
- Sliders on the Budget, the Tax Code and the regional fund now draw their track.

## [0.5.3-gate.1] - 2026-10-31 (V5.3 block 0, readability and feeling)

### Added

- The chief of staff's monthly briefing: three priorities, each with a Go, and what last month's choices did.
- Audiences that speak, outcome tones, a mood badge, graphic front pages and visible motion.
- Music that follows the tension, stings, and 78 voiced lines.
- Booking in the Diary grid.

### Changed

- Every tab and the inbox carry about a third less text.

## [0.5.2] - 2026-10-30 (V5.2, people who talk)

### Added

- Audiences with levers and topics, the phone, visitors, and twelve more summit scenes.
- Faces for the chiefs of the firms and for the politicians, in five moods, with backdrops behind them.
- Charts on five panels; front pages and speakers.
- Dismissing a minister, the Diary as a month grid, and votes shown with their counts.

### Changed

- Requests never hold the clock.
- Relations read as feelings, and a plant shows its progress.

## [0.5.1] - 2026-10-23 (V5.1, the shell)

### Added

- A new look: graphite panels and one accent taken from the played nation's flag.
- A docked workspace under a domain sidebar, a title bar, a folding figure strip and an inbox.
- Glossary terms with tooltips, an A-Z Glossary tab, and F1 to walk the terms on screen.
- A country box on a click on the map, and its actions on a right click.
- A text size setting, F11 for fullscreen and a resizable window.
- The embassies the nations already hold.

### Changed

- The month end no longer freezes the screen.
- Another nation's approval is a range with its source, not the true figure.
- Saves from earlier builds no longer load.

### Fixed

- Buttons that did nothing on a held click.
- A freeze when placing a plant outside your country.
- Buttons stretched across the whole width of a panel.

## [0.5.0] - 2026-10-20 (V5.0, foundations)

### Changed

- The month end takes about half the time, with identical outcomes.

### Fixed

- A crash on save, then menu, then load.
- An 11-second month end.

## [0.4.0] - 2026-10-18 (V4, the world wants things)

The first tier recorded here; its record is the close-out section of docs/tiers/v4.md, and
the tag `v4-end` marks it.
