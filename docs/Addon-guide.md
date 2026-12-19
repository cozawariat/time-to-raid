# Time to Raid

Time to Raid is an English-language guild raid planner for World of Warcraft: Forever 1.60.1 (Interface 16001).

## Install

1. Extract the `TimeToRaid` folder into `World of Warcraft/_forever_/Interface/AddOns`.
2. Check that the manifest is at `Interface/AddOns/TimeToRaid/TimeToRaid.toc`.
3. Start the game, enable **Time to Raid** in the AddOns list, and type `/ttr`. Guild members who want to share availability or reply need the addon too.

## Use

- **Essential** opens by default for guild members without organizer permissions. Characters outside a guild open the full calendar in demo mode by default. In **Essential**, browse all upcoming raids in **Events**, check who signed up, and respond with **Going** or **Can't attend**. In **Availability**, edit your weekly schedule and roles or choose a 12-hour or 24-hour time format.
- Use the red arrow button next to **Close** to switch between **Essential** and **Full view**. The addon remembers your choice on each character.
- Pick a raid from the searchable list in **Events**. Version 0.6.8 filters older dungeon entries out of the addon's calendar and notifications.
- In **Availability & Roles**, select all roles your character can play and choose your time zone. At least one role is required to save. New profiles start with the UTC offset from your system clock. The Time zone menu lists fixed offsets with example locations and can detect your current offset again. Weekly hours and date overrides use the saved time zone. Hover over a likelihood button to see its label. Pick 1, 2, 3 or 4 hours or use ∞ for an open-ended session. Set a reminder every 1 to 7 days.
- In **Calendar**, click a day to see its **Availability**. Use the time slot buttons or arrows to see who is available for each suggested slot. **New event** uses the displayed slot. The **Events** tab appears on dates with at least one proposal or scheduled event. The calendar and event form show dates and 24-hour times in your chosen time zone. A player's entry shows their start as it appears to you and their declared duration, for example `21:00 +3h`. Hover over a day for a preview.
- Filter the heatmap by guild rank, player and role. A character must match each filter with a selection. Where several values are selected in the same filter, matching any one is enough. The duration dropdown selects slots of 1, 2, 3 or 4 hours and defaults to 2 hours. **Prio** adds a bonus once per available Tank or Healer. Edit the likelihood points and the bonus in **Settings → Heatmap scoring**.
- In the Calendar sidebar's **Availability** tab, check **Change availability for this day specifically** to edit the selected date's likelihood, start time or duration. The changes save immediately. Choose **None** to mark a date unavailable. Uncheck the box to clear the date's overrides and restore the weekly schedule.
- A subtle blue border marks dates where you've overridden your weekly availability. Day tiles show up to two events, with orange for proposals and blue for scheduled raids. Scheduled raids appear first by default. Change the order in **Settings**. Hover over an indicator for the start time, full name and up to 10 registered players. Click **+** to open **Events** and browse all raids for the date with the arrows below the banner.
- **Schedule event** submits a native guild signup for a raid using the realm's calendar time. In **Manage**, **Sync WoW Calendar** updates a linked entry or verifies a pending calendar request. WoW's calendar permissions apply to updates and deletions. The addon and the game calendar keep their own signup lists.
- Hover over a player and hold **Shift** to see their recurring availability for all seven days of the week.
- Use **Going** or **Can't attend** in the sidebar. The Guild Master sets organizer permissions in **Settings**. Organizers can use **Manage** to schedule, edit or delete events. Before an event starts, organizers can also return it to a proposal, add guild members, or remove people from the attendee list with the button next to their name. Members can update their own RSVP after an organizer adds or removes them.
- The forecast on the event form uses the game's instance loading-screen artwork with a consistent crop and shading.
- Click the calendar icon near the minimap's mail indicator for proposals and due reminders. Hold **Shift** and drag the icon to move it. Its position is saved per character.
- Choose **Graphite** or **WoW Native** in **Settings**. **Graphite** is the default. **WoW Native** uses the game's built-in portrait window, tabs, and controls.

Forecasts count characters who can attend the entire time slot. The default scores are 1, 2, 3 and 4 for **Low** through **Certain**, with a 2-point **Prio** bonus. **None** makes a character unavailable. An unavailable date overrides the recurring schedule, including when a raid extends into that date. A saved declaration stays in the forecast until you change it. The day panel shows how many declarations are overdue or missing.

## Guild sync

The addon sends saved changes to availability, events, attendance and guild permissions to online guild members as soon as they are made. Live updates take priority over background sync and are retried if the game temporarily limits addon messages. The addon catches up automatically on login, after joining a guild, when the roster goes from no other online guild members to at least one, and every five minutes.

The lower-left corner shows whether your changes are saved locally, waiting for confirmation, or confirmed by at least one other guild member. Confirmation needs a receiving client with version 0.6.7 or later. Pending changes stay on your character through a reload and are checked again when guild members come online.

The addon compares version summaries and requests missing or newer records. To receive a raid proposal, edit or deletion, an authorized organizer with a verified copy must be online. Any member can relay cached availability and responses. A newer cached copy of a verified record waits for confirmation. Older packets cannot roll back a newer accepted revision, and confirmed deletions keep a marker so older copies cannot restore the event.

Date-specific likelihood and start/duration changes merge independently across dates. An event's time and approval have separate versions. If an organizer approves an old time while someone else changes the slot, the updated event remains a proposal and the sidebar asks the organizer to schedule it again. Two simultaneous edits to the same slot resolve in the same order on every upgraded client. Edit and management controls check that the event is still the version the organizer opened.

In **Settings**, only the Guild Master sees the rank controls and can save the guild's permissions. Other guild members see a brief explanation. Guild members should upgrade together so their addons apply the same event verification rules. Existing verified events stay available locally while organizers are offline.

Guild members need version 0.6.4 to share all selected roles and availability in a non-UTC time zone. For profiles saved in UTC, version 0.6.3 still receives a single role and one-hour availability. Local regression checks simulate the game APIs and the exchange between several guild clients. Live multiplayer sync and minimap positioning still need in-game verification.
