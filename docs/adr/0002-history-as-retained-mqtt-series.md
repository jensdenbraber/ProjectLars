---
status: accepted
---

# History reaches the Dashboard as retained MQTT series, not over HTTP

Area screens chart a Reading's History over 24 u or 7 dagen, and Lars keeps 7 days of it. The Dashboard gets History the same way it gets live Readings. For each Reading and range, Lars keeps one retained MQTT message: fixed slots of 5 or 30 minutes, each with its mean, min and max. For each Appliance state it keeps one message with its runs over 7 days. Lars republishes these every 5 or 30 minutes, and the Dashboard subscribes to a series while an Area screen shows it.

We chose this for two reasons. The UX fixed exactly two ranges with no zoom or pan, so precomputed series answer everything the chart asks. And it keeps one channel to Lars: History goes through the same Transport seam, protocol module, simulated Lars and test harness as live Readings, and a reconnect refills it the same way, from retained messages.

## Considered options

- **HTTP from the Pi** (`GET /history?…`): ordinary request/response that curl can test. But it is a second channel to Lars with its own failures. The Pi's web server would have to serve or proxy a route, which [ADR 0001](0001-static-spa-asks-nothing-of-its-server.md) keeps it free of. Tests and the simulated Lars would need a second seam with its own adapters.
- **Request/response over MQTT:** any range on demand. But MQTT 3.1.1 has no response topic or correlation data, so both sides would need request ids, per-client reply topics, timeouts and retries, all for ranges the chart never asks for.

## Consequences

- Lars's History service does the slotting and averaging, and must republish on time. The chart is as current as the last republish, plus the live value the Dashboard joins at the right edge.
- Each series is a few kilobytes and arrives again on every subscribe and reconnect. That is fine on Lars's Wi-Fi. Free zoom or longer ranges would mean revisiting this choice.
- The Dashboard works out gaps, the range's min and max, and past Warnings from the series, so Lars needs no maximum ages or thresholds.

Decided in [History on the Dashboard: loading past Readings for the Verloop chart](https://github.com/jensdenbraber/ProjectLars/issues/118).
