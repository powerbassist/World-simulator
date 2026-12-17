#!/usr/bin/env bash
# Runs every headless test. Non-zero exit if any of them fails.
set -uo pipefail
cd "$(dirname "$0")/.."

tests=(
  tests/test_data.gd
  tests/test_political_systems.gd
  tests/test_clock.gd
  tests/test_economy.gd
  tests/test_growth_causes.gd
  tests/test_firm_term_label.gd
  tests/test_growth_block.gd
  tests/test_budget.gd
  tests/test_effects_strip.gd
  tests/test_finance_sectors.gd
  tests/test_finance_of_which.gd
  # One money scale: every money figure through effects_strip.gd, each tier on a row.
  tests/test_money_scale.gd
  tests/test_industry_tab.gd
  tests/test_sectors_overview.gd
  tests/test_sectors_timeline.gd
  tests/test_sectors_panel.gd
  tests/test_sectors_retro.gd
  tests/test_firm_sheet.gd
  tests/test_industry_closure.gd
  tests/test_region_fund.gd
  tests/test_register_panel.gd
  tests/test_register_follow.gd
  tests/test_line_register_ui.gd
  tests/test_line_draft.gd
  tests/test_line_mode.gd
  tests/test_line_sheet.gd
  tests/test_escape_tooltip.gd
  tests/test_station_sheet.gd
  tests/test_unit_build_sheet.gd
  tests/test_works_page.gd
  tests/test_region_sheet.gd
  tests/test_region_map.gd
  tests/test_need_lens.gd
  tests/test_region_load.gd
  tests/test_region_arrival.gd
  tests/test_called_event.gd
  tests/test_decision_cards.gd
  tests/test_sector_warning_view.gd
  tests/test_opinion.gd
  tests/test_polling_panel.gd
  tests/test_approval_record.gd
  tests/test_state_copy.gd
  tests/test_nation_fields.gd
  tests/test_tick_levers.gd
  tests/test_diplomacy_parallel.gd
  tests/test_electoral_systems.gd
  tests/test_elections.gd
  tests/test_government.gd
  tests/test_government_panel.gd
  tests/test_censure.gd
  tests/test_discipline.gd
  tests/test_dissolution.gd
  tests/test_election_panel.gd
  tests/test_legislature.gd
  tests/test_finance_bill.gd
  tests/test_finance_autumn.gd
  tests/test_bill_queue.gd
  tests/test_goal_read.gd
  tests/test_finance_read.gd
  tests/test_finance_rows.gd
  tests/test_investment_refusal.gd
  tests/test_bill_verbs.gd
  tests/test_order_paper.gd
  tests/test_law_filters.gd
  tests/test_tax_library.gd
  tests/test_amendment.gd
  tests/test_transition.gd
  tests/test_scenario.gd
  tests/test_diplomacy.gd
  tests/test_embassies.gd
  # The V5.1 play gate's state-visit cadence: a host receives a state visit at
  # most once per host_interval_months, the idle player is one partner among
  # many, on every playable, through WorldMonth.
  tests/test_visit_cadence.gd
  tests/test_trade.gd
  tests/test_coercion.gd
  tests/test_orgs.gd
  tests/test_council.gd
  tests/test_foreign_policy.gd
  tests/test_defence.gd
  tests/test_calendar.gd
  # V2.4a: the ribbon is the day surface, and its wiring (day-tick dirty,
  # furniture coverage, register-sourced tooltip) can fail silently -- most U1
  # bugs this project shipped were silent, and the drawn pixels themselves are
  # the screenshot pass's job, not a raster change-detector in here.
  tests/test_ribbon.gd
  tests/test_horizon_items.gd
  tests/test_file_page.gd
  tests/test_folder.gd
  # test_summits.gd was authored at V2.4b and never added here, so it ran only
  # by hand and went unnoticed for two sessions while SAVE_VERSION moved to 28
  # and then to 29 under its own frozen "!= 27" pin -- test_companies.gd's
  # failure at V1.5a in a new place: a check that silently covers less than it
  # appears to.
  tests/test_summits.gd
  tests/test_people.gd
  tests/test_president.gd
  tests/test_division_terms.gd
  tests/test_address.gd
  tests/test_deal.gd
  tests/test_words_on_acts.gd
  tests/test_audience_talk_only.gd
  tests/test_firm_region_asks.gd
  tests/test_bloc_voice.gd
  tests/test_measure_polls.gd
  tests/test_start_regard.gd
  tests/test_audiences.gd
  tests/test_audience_summons.gd
  tests/test_levers.gd
  tests/test_phone.gd
  tests/test_shadows.gd
  tests/test_lies.gd
  # V5.2 c1c: a crossed accomplice is a broken word; a bribe buys the act, not the person.
  tests/test_accomplice.gd
  tests/test_audience_triggers.gd
  # V4.11: the derived grade (playable / simulated / outline) and its scanner.
  tests/test_roster.gd
  # V4.11b: the real endowments and the outline register, as content.
  tests/test_endowments.gd
  tests/test_map_outlines.gd
  # V4.7a: the chiefs -- the firm->person edge and the executive stopgap's
  # schema state, registered at authoring time like everything above it.
  tests/test_chiefs.gd
  # V4.3's machine test, registered at authoring time in this list rather than
  # discovered later -- the three-instance lesson above (summits, cabinet,
  # companies) is why it lands here unread.
  tests/test_characters.gd
  # V4.3's surface scanner: the register is the list. Registered at authoring
  # time for the same reason.
  tests/test_surfaces_people.gd
  # ...and test_cabinet.gd was the THIRD instance, found by the V1.6 playability
  # audit: 55 test files on disk against 54 here. It covers can_assign, assign,
  # effectiveness and resignations -- a player verb (an office row's Give it to, in People) and one
  # of the three bookable diary verbs. It passes, so nothing was hidden by it; what
  # was hidden is that nobody would have known if it stopped passing.
  tests/test_cabinet.gd
  # test_companies.gd was authored at V1.4a and NEVER ADDED HERE, so V1.4a, V1.4b and
  # V1.4c all shipped with their own test file running only when invoked by hand. Found
  # at V1.5a by noticing test_society.gd was absent from a green suite and looking at
  # the list -- docs/people-model.md §9's finding in a new place: a check that silently
  # covers less than it appears to.
  tests/test_companies.gd
  # V5.3 a, A3 + A4: the ownership and structure verbs as processes.
  tests/test_processes.gd
  # V5.3 a: the sectors of each spending line (data/domains/, A2).
  tests/test_domains.gd
  tests/test_sector_channels.gd
  tests/test_sector_priority.gd
  tests/test_sector_warnings.gd
  tests/test_process_asks.gd
  tests/test_negotiation.gd
  # V5.3 a: the plant closures (B7's industry supply).
  tests/test_closures.gd
  # V4.7a: the two-tier register -- tiers, sparse fallback reads, and the
  # from_dict alias fix's mutation + lossless-roundtrip pins.
  tests/test_companies_tiers.gd
  tests/test_content_memos.gd
  tests/test_society.gd
  tests/test_demography.gd
  tests/test_unrest.gd
  tests/test_media.gd
  tests/test_cycle.gd
  tests/test_inflation.gd
  # V4.7b: the autonomy machine -- determinism, tick order, single writer,
  # body silence, zero-sum, and the three mechanics by construction.
  tests/test_industry.gd
  # V4.7b's UI surfaces -- the pending mark, the announce memory and the
  # panel's autonomy sections pinned through main's own memory dicts and
  # LIVE controls (queue_free is deferred; same-frame reads see ghosts).
  # Registered at authoring time per the pass-5 fleet's find: the silent
  # class is why this file exists.
  tests/test_industry_surfaces.gd
  # V4.2: the per-law effect ledger -- realized deltas (the clamp speaks for
  # itself), per-act accumulation, repeal subtracting through the ONE applier,
  # the refusals (constitutional, unrecorded), event silence, round-trip.
  tests/test_statute_ledger.gd
  # V5.3 fix pass, pain 11: a passed repeatable law is offered again and a second
  # passage lays its effects on again, into the same ledger entry.
  tests/test_law_reoffer.gd
  # V4.2 T2: the composition machine -- the draft refusals, the budget
  # arithmetic and the derived price, countdown-to-composition, the legality
  # scan finding composed laws, the repeal draft (negated preview, NOT in
  # effects), determinism, round-trip + absence, and the price table's bloc
  # vocabulary pinned against BLOC_KEYS.
  tests/test_statute_compose.gd
  # V4.2 T4: custom tax keys through the params register -- birth writes rate
  # AND params (apply registers before the rate moves, or commit would refuse
  # its own applier), the zero-reference rule, the ONE erosion curve, opinion
  # at the shared scale, the authored five bit-identical, commit's custom
  # plumbing, one key one birth, repeal keeps the params, round-trip.
  tests/test_statute_tax.gd
  # V4.2 T5: the tax panel, the bill briefing and the two paid polls, pinned
  # through the real main.tscn -- every leg here can fail silently (a rate
  # row off a hand-written list, a quoted-not-landed price, an uncharged or
  # re-rollable poll, a forecast that never firms), and the single-writer pin
  # on poll_purchases is a source scan no sim-side test can see.
  tests/test_statute_surfaces.gd
  # V4.2 T6: the assembly's own life -- the idle hazard band, a bill dividing
  # with no player action, the endorsement moving its division and charging
  # once, the chief-backed lobby naming a real law and a real chief, the
  # in-flight guard, determinism, the has_budget gate, round-trip. Registered
  # at authoring time per the pass-5 fleet's find.
  tests/test_statute_assembly.gd
  # G8 (V5.1 play gate): a commissioned poll's price -- flat euros, the same
  # for every nation, and exactly what buy_poll() charges the debt.
  tests/test_poll_cost.gd
  # V4.2 T7: the grown book's content shape -- counts, theme and per-bloc sign
  # coverage, spread bands -- re-derived from JSON beside tools/law_lint.py.
  tests/test_law_content.gd
  # V4.4: re-derive event_lint.py's E1b per-choice mean and business-worst bands;
  # shell-only lint rules otherwise never run in the agent suite.
  tests/test_event_content.gd
  # V4.4: a chain may arm a hook event (pass 17's cooldown floor keeps the hook
  # door off it) -- loads clean; the collision-key legs stay on fixtures.
  tests/test_event_chain_loader.gd
  tests/test_credit.gd
  tests/test_tax.gd
  tests/test_finances_panel.gd
  tests/test_finance_list.gd
  tests/test_sector_columns.gd
  tests/test_ledger_box.gd
  tests/test_finance_draft.gd
  tests/test_finance_editor.gd
  tests/test_finance_fixed.gd
  tests/test_finance_lever.gd
  tests/test_finance_sheet.gd
  tests/test_finance_document.gd
  tests/test_finance_tray.gd
  tests/test_finance_autumn_ui.gd
  tests/test_law_gate.gd
  tests/test_sectors.gd
  tests/test_projects.gd
  tests/test_campaign.gd
  # V5.2 C6: campaigns paid by the party -- price, income, payment, stop, ceiling.
  tests/test_party_money.gd
  tests/test_pledges.gd
  # V4.1: the programme register machine -- the offer, the once-only term-start
  # choice, the three conclusions through the ONE applier, the derived progress,
  # and the leaf contract (preloads, AI inert, no hand-written id list).
  tests/test_programme.gd
  # V4.1: the credit CHANNEL -- the pulse Opinion prices, the bounded stock,
  # the decay band, and the main.gd tick ordering the same-month guarantee
  # rests on. PROGRAMME_SPAN is deliberately not pinned; the sweep owns it.
  tests/test_programme_channel.gd
  # V5.3 call A (PR 1, sim): Opinion.causes splits approval's target into its terms,
  # summing exactly, with the lag; the History entry carries the split.
  tests/test_approval_causes.gd
  tests/test_approval_card.gd
  tests/test_approval_move.gd
  # Screen C: every row of that split falls in one family of data/cause-families.json.
  tests/test_cause_families.gd
  tests/test_offsets_by_source.gd
  # V4.6: the goods register and the recipe table -- the register's size and
  # category coverage, and the cross-file rule that makes an input naming a good
  # nobody declares a LOAD ERROR rather than a recipe that produces nothing.
  tests/test_commodities_data.gd
  # V4.6: the commodity state and the production tick -- the leaf property, the
  # single writer, determinism across twelve months, and the two bounds a
  # shortage would otherwise escape (no NaN, prices inside the band).
  tests/test_commodities.gd
  tests/test_referendum.gd
  tests/test_upper_house.gd
  tests/test_judiciary.gd
  tests/test_events.gd
  tests/test_event_arm.gd
  tests/test_event_speaker.gd
  tests/test_front_page_entry.gd
  tests/test_e1b_gate.gd
  tests/test_events_probe_shards.gd
  # V5.3 a + b, B7: the density probe's counting rule (tools/density_count.gd).
  tests/test_density_count.gd
  tests/test_quiet_month.gd
  tests/test_refusal_risk.gd
  tests/test_matter_people.gd
  tests/test_exposure.gd
  # V4.4 T11: the event plate library -- the generator's --dry-run pinned
  # set-equal to what the helper can name, every nameable plate bytes-loading
  # once any ships, no orphan art, and the one-reader rule over src/ui.
  tests/test_event_art.gd
  # V4.4 T7: the desk figure on the top bar -- the empty desk reads a clear
  # state and stays visible, the count is the queue's own and the tooltip names
  # the worst severity, and the brass mark keys on the same read the strip does.
  tests/test_top_bar_desk.gd
  tests/test_strip_readings.gd
  tests/test_tip_popup.gd
  tests/test_glossary.gd
  tests/test_term_text.gd
  tests/test_play_gate_terms.gd
  tests/test_no_raw_tags.gd
  tests/test_glossary_panel.gd
  tests/test_country_box.gd
  tests/test_head_of_government.gd
  tests/test_month_close_pause.gd
  tests/test_effect_baselines.gd
  tests/test_inbox_stays.gd
  tests/test_tooltip_clicks.gd
  tests/test_real_click.gd
  tests/test_request_lane.gd
  tests/test_result_tone_lint.gd
  tests/test_emotion_kit.gd
  tests/test_music.gd
  tests/test_emotion_wiring.gd
  tests/test_voice_lines.gd
  tests/test_audience_scene.gd
  tests/test_audience_flow.gd
  tests/test_audience_levers.gd
  tests/test_talk_menu.gd
  tests/test_audience_states.gd
  tests/test_audience_money.gd
  tests/test_audience_close_fixes.gd
  tests/test_exposure_desk.gd
  tests/test_audience_load.gd
  tests/test_phone_ui.gd
  tests/test_request_arrival.gd
  tests/test_arrival_speed.gd
  tests/test_pregate_records.gd
  tests/test_headlines.gd
  tests/test_speaker_lines.gd
  tests/test_voices.gd
  tests/test_person_voice.gd
  tests/test_inbox_notes.gd
  tests/test_d_wiring.gd
  tests/test_broken_word_card.gd
  tests/test_campaign_chest.gd
  tests/test_front_page.gd
  tests/test_legislature_dissolve.gd
  tests/test_table_bill.gd
  tests/test_forecast_reads.gd
  tests/test_law_verbs.gd
  tests/test_poll_card.gd
  # An ownership bill that passes while its firm's process is refused says so in one line.
  tests/test_bill_refusal_line.gd
  tests/test_tabled_ui.gd
  tests/test_bill_card.gd
  tests/test_bill_notice.gd
  tests/test_dismiss_ui.gd
  tests/test_diary_grid.gd
  tests/test_diary_tiles.gd
  tests/test_diary_chips.gd
  tests/test_diary_month_page.gd
  tests/test_deal_scene.gd
  tests/test_diary_room.gd
  tests/test_economy_legend.gd
  tests/test_figure_pieces.gd
  tests/test_economy_vote.gd
  tests/test_feelings.gd
  tests/test_placement_points.gd
  tests/test_button_sizes.gd
  tests/test_chart_kit.gd
  tests/test_bureau_kit.gd
  tests/test_chart_series.gd
  tests/test_panel_charts.gd
  tests/test_prose_budget.gd
  tests/test_priorities.gd
  tests/test_briefing_hold.gd
  tests/test_briefing_retro.gd
  tests/test_briefing_effects.gd
  tests/test_briefing_go.gd
  tests/test_briefing_clock.gd
  tests/test_law_list.gd
  tests/test_law_path.gd
  tests/test_territory.gd
  tests/test_clock_doors.gd
  tests/test_clock_holds.gd
  tests/test_clock_states.gd
  tests/test_month_stop.gd
  tests/test_consequence_card.gd
  tests/test_dead_ends.gd
  tests/test_polls_closed.gd
  tests/test_person_links.gd
  tests/test_state_visit.gd
  tests/test_summit_flow.gd
  tests/test_findable_terms.gd
  tests/test_effects_ledger.gd
  tests/test_hold_reason.gd
  tests/test_glossary_tip.gd
  tests/test_outliner.gd
  tests/test_geography.gd
  # V2.5: the partition closes, the deviation is zero-mean, and the register still
  # has exactly one reader.
  tests/test_regions.gd
  tests/test_region_funds.gd
  tests/test_units.gd
  tests/test_unit_programmes.gd
  tests/test_lines.gd
  tests/test_line_links.gd
  tests/test_line_readers.gd
  tests/test_line_payoff.gd
  tests/test_line_whatif.gd
  tests/test_unit_overrun.gd
  tests/test_unit_envelope.gd
  tests/test_unit_warnings.gd
  tests/test_screen_reads.gd
  # V2.7: the graph is content, the index is mean-one in output weights, and the
  # leaf takes Dictionaries and preloads nothing but its own constants.
  tests/test_network.gd
  # V5.4b: the imported network layers against the data gate's measured counts.
  tests/test_network_data.gd
  # V5.4d: the 1' elevation grid's loader and the sliced route search, pinned to the probe.
  tests/test_route_search.gd
  tests/test_route_real.gd
  # V5.4d: the baked region raster against Region.region_at_lonlat.
  tests/test_region_raster.gd
  # V5.4d T3: the river class per crossing (river_crossings.geojson), pinned, with two crossings the search can price.
  tests/test_river_crossings.gd
  # A nation's outline is the dissolve of its regions: the national line and the region edges are one set of vertices.
  tests/test_national_outline.gd
  # No world outline lies on a roster nation by more than a sliver (Northern Cyprus did).
  tests/test_world_overlap.gd
  # V5.4b legend C: every ATTRIBUTION.md Credit: line has a row in data/credits.json and every drawn layer a source.
  tests/test_credits.gd
  tests/test_migration.gd
  # V2.6c: the third flow on the population registers -- direction, exact
  # conservation over the COMBINED flow, Luxembourg's one-region bound, and the
  # field's own import contract.
  tests/test_natural_change.gd
  tests/test_siting.gd
  # V2.8: the mix is a partition that reads exactly its content with no plants,
  # the dependency deviation is exactly 0.0, and the grid stays national.
  tests/test_energy.gd
  tests/test_law_panel.gd
  tests/test_nation_panel.gd
  tests/test_calendar_panel.gd
  tests/test_people_panel.gd
  tests/test_people_roster.gd
  # V4.6's read-only commodity surface: the panel registers and renders at month
  # 0, the shortage alert flips on its threshold, and the two map modes are
  # registry entries the switcher grows without a legend edit. Registered at
  # authoring time -- the four historical omissions (companies, cabinet, summits,
  # map_plants) are why it lands here unread.
  tests/test_commodities_panel.gd
  # V4.1: the agenda surface -- the term-start pause, the offer built from the
  # register, the choose command path, the derived progress bar, and the cards.
  tests/test_programme_file.gd
  # The programme ruler: its states in the Overview lane and the strip's cell, and a surplus said by its size.
  tests/test_programme_ruler.gd
  # V2.3's pipeline: orphan art refused, the bytes-not-load() path held green
  # headless, the missing-portrait fallback, one committed icon per registered
  # window, and the card showing the player's leader's art.
  tests/test_portraits.gd
  tests/test_game_loop.gd
  tests/test_menu.gd
  tests/test_build_info.gd
  # V5.0 fix pass: the play gate's crash -- save, back to the menu, continue,
  # and the Overview drawn on the loaded game.
  tests/test_save_cycle.gd
  # V4.8c: the message-settings register, and the lapse guard that keeps the
  # arrival pause's contract for a category set not to pause.
  tests/test_message_settings.gd
  # V5.1-0c: the OS window -- resizable with a floor, a drag kept across the
  # menu, F11 for fullscreen.
  tests/test_window_mode.gd
  # V4.9a: the staged boot behind the loading screen (stage table, a bar that
  # never goes back, main.gd taking the loader and state it was handed) and the
  # motion vocabulary (the pure roll, off under --headless, time-based tweens,
  # the window and clock wiring).
  tests/test_boot_stages.gd
  tests/test_motion.gd
  # V4.9b: election night -- the regions declare, the figures end on the
  # result's own, the verdict last; skip, the footer button, rebuild and wall-clock.
  tests/test_election_night.gd
  # V4.9c: the synthesized sound set -- the election sting's bytes pinned
  # through its move, every sound deterministic, unclipped and click-free, the
  # level ladder and seamless beds measured on the rendered samples; the
  # wiring (settings gate, window gestures, pause, the event sting's band) and
  # a bed's swell, Ambience off and fade-out.
  tests/test_sound.gd
  # V5.2d playback: the speaker's clip by the manifest's hash of the shown line,
  # Voices / Sound Off silent, an arrival speaks and a load's desk does not.
  tests/test_voice_playback.gd
  tests/test_map_view.gd
  tests/test_map_layers.gd
  tests/test_legend_clear.gd
  tests/test_map_details.gd
  tests/test_top_bar_tiles.gd
  tests/test_map_markers.gd
  tests/test_map_cities.gd
  tests/test_map_ground.gd
  tests/test_ground_pyramid.gd
  tests/test_elevation_grid.gd
  tests/test_ground_cover.gd
  tests/test_map_net.gd
  tests/test_map_glyphs.gd
  tests/test_map_labels.gd
  tests/test_map_fill_mesh.gd
  tests/test_map_plants.gd
  tests/test_map_network.gd
  tests/test_map_flows.gd
  tests/test_shell.gd
  tests/test_shell_stack.gd
  tests/test_shell_fit.gd
  tests/test_workspace.gd
  tests/test_dock_fit.gd
  tests/test_layout_walker.gd
  tests/test_panel_kit.gd
  tests/test_hud.gd
  tests/test_gap_bars.gd
  tests/test_ui_theme.gd
  tests/test_scroll_gap.gd
  tests/test_grade.gd
  tests/test_backdrop.gd
  tests/test_ui_fit.gd
  tests/test_map_ownership.gd
  tests/test_load_hygiene.gd
  tests/test_load_inbox.gd
  tests/test_game_reload_records.gd
  tests/test_accent_rule.gd
  tests/test_presidency_page.gd
  tests/test_save_load.gd
  # The test audit: a PLAYED game through the disk -- the reflective walk over
  # a state nobody hand-built, no NAN in the save, and twelve months after the
  # load identical to twelve months without one.
  tests/test_save_continuity.gd
  tests/test_balance.gd
  # The game's month as ONE function: its step order, the hook as a seam, and
  # no hand copy of the month left in any harness.
  tests/test_world_month.gd
  # V5.1-0a: that month across frames -- held clock, deferred input, and the
  # month run in slices saving as the month run whole.
  tests/test_month_runner.gd
  tests/test_dev_commands.gd
  tests/test_dev_console.gd
  tests/test_dev_console_game.gd
  # V5.1-0a: the budget's forecast off the frame -- exact, quiet-debounced,
  # kept while it updates.
  tests/test_budget_forecast.gd
  # The forecast's world copy: shares content, walks by StringName, same paths.
  tests/test_forecast_copy.gd
  # What an event's answer books, by group: the card's figures are the Events line it moves.
  tests/test_event_points.gd
  # Every check in this one pins a KNOWN BUG rather than a feature -- it is the
  # playability audit's register, and it turns red when somebody FIXES one.
  # See docs/playability-audit.md.
  tests/test_playability.gd
  # V4.5b2 T6: the council panel's verbs, the desk mark and the Europe figure.
  tests/test_orgs_panel.gd
  tests/test_acknowledgments.gd
  # V5.1b: the localisation plumbing -- tables, the switch, row keys, the lint, the fit sweep.
  tests/test_strings.gd
  tests/test_settings_language.gd
  tests/test_interface_size.gd
  tests/test_i18n_lint.gd
  tests/test_i18n_fit.gd
  tests/test_date_text.gd
  tests/test_num.gd
  tests/test_i18n_rows_lint.gd
  tests/test_i18n_rows.gd
  # V5.3-0: the staff kind -- the chief of staff loads and moves no number.
  tests/test_staff_kind.gd
  # Dev health: one helper moves the real cursor (off by default), and a lint fails any other.
  tests/test_os_cursor.gd
  # The author, 2026-12-15: no standing sentence explains a screen (TipOn, HintOnce, the removed list).
  tests/test_explainers.gd
  # Dev health: every tools/*.gd compiles -- no test loads them, so a moved sim
  # signature broke the probes and the screenshot driver silently (QA, #256 vs #257).
  tests/test_tools_parse.gd
  tests/test_screenshot_guards.gd
)

# THE RUNNER IS THE WHOLE GATE -- CI runs this same script -- so a test file on disk that is
# missing from the array above runs NOWHERE, and passes for as long as nobody looks.
# That has now happened four times (test_companies at V1.4a, test_cabinet, test_summits
# at V2.4b, test_map_plants at V2.8), each found by eye whole sessions later, and each
# time the response was to add the one file rather than to close the class. Counting the
# directory closes it: an unregistered test is a RED suite in the session that writes it,
# which is the only moment the omission is cheap. A warning here would be read as noise
# and skipped, which is the failure this replaces.
unregistered=""
for f in tests/test_*.gd; do
  case " ${tests[*]} " in
    *" $f "*) ;;
    *) unregistered="$unregistered $f" ;;
  esac
done
if [ -n "$unregistered" ]; then
  echo "test files on disk but absent from this runner:$unregistered" >&2
  echo "add them to tests=() above -- an unregistered test runs nowhere" >&2
  exit 1
fi

# --print-tests: the machine-readable registry (the GUI and any caller read
# the list from here so the array above stays the only list anywhere).
if [ "${1:-}" = "--print-tests" ]; then
  printf '%s\n' "${tests[@]}"
  exit 0
fi

# Python is a gate dependency now -- tools/import_data.py already made it
# one for the import pipeline. Fail loud, never silent. `python3` too: a stock
# Debian/Ubuntu has no `python`, and the public-repo stranger test (a blank
# Ubuntu following only the README) stopped here on its first command.
py=""
for cand in python python3; do
  if command -v "$cand" >/dev/null 2>&1; then py="$cand"; break; fi
done
if [ -z "$py" ]; then
  echo "python not found (tried python, python3) -- the suite runner needs it (tools/suite_runner.py)" >&2
  exit 2
fi
# The tests that run a tools/*.py themselves (test_portraits, test_event_art) read it.
export SUITE_PYTHON="$py"

# CI only: SUITE_SHARD=K runs shard K of tools/ci_shards.json instead of the
# whole registry (a private repo's runner has 2 cores -- see that file). The
# check first: a registered test in no shard would run nowhere on CI.
if [ -n "${SUITE_SHARD:-}" ]; then
  shard_list=$(printf '%s\n' "${tests[@]}" | "$py" tools/ci_shards.py --shard "$SUITE_SHARD") || exit 1
  mapfile -t tests <<< "${shard_list//$'\r'/}"  # Windows python prints CRLF
fi

# Step 0: the gate tests its own tooling before it gates anything else.
"$py" tools/suite_runner.py --selftest || exit 1
"$py" tools/screenshot_all.py --selftest || exit 1

# A FRESH CLONE HAS NO .godot/, AND WITHOUT ONE THERE IS NO
# global_script_class_cache.cfg -- so every `class_name` in a committed addon is
# unresolvable and DialogueManager, the project's one autoload, fails to parse
# (the V2.8 review's cloning finding). One import pass builds the cache; the
# runner also does this, but keep it here so the error text is the bash one
# on a machine whose python is missing.
if [ ! -d ".godot" ]; then
  echo "no .godot/ -- importing once so the script class cache exists" >&2
  case " $* " in
    # Isolation (the runner's default) covers this import too: a cold --import
    # writes the user dir, and is the step override.cfg was measured NOT to
    # redirect (V5.0b). Only --no-isolate imports against the real one.
    *" --no-isolate "*) godot --headless --import >/dev/null 2>&1 || true ;;
    *)
      import_appdata="$(mktemp -d)"
      APPDATA="$import_appdata" XDG_DATA_HOME="$import_appdata" \
        godot --headless --import >/dev/null 2>&1 || true
      rm -rf "$import_appdata" ;;
  esac
fi

# One execution core. The status line, per-test capture, noise filter and
# script-error scan that lived below this point moved into it, so they exist
# in exactly one place. Flags pass through: -j1 for sequential, --verbose
# for the old print-everything stream.
exec "$py" tools/suite_runner.py --ci "$@" "${tests[@]}"
