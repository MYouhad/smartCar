# Dev4 Commit Ledger

Last verified: 2026-12-08
Branch: `dev4/maps-messaging-notifications`
Dev4 merge/base: `58731895514cbc5b3ec5ad99cbddb04afaa7026a` (`2026-12-03`, merge of `MYouhad:main`)

## Verified counts

The ledger separates feature work from synchronization and documentation commits:

- **Post-merge functional Dev4 commits:** 40, from the base above through `48486886399c449abee52f58a1237938e2984e72`.
- **Lifetime functional Dev4 commits:** 46 (6 functional commits before the base plus 40 after it).
- **Post-merge testing/quality contributions:** 2, recorded separately from functional totals.
- **Branch-exclusive commits before the base:** 7. One is the upstream synchronization merge `7ec0edb4251b92efbc1b43146fad6cd3c4da4e7c`; it is listed separately and excluded from functional totals.
- The earlier reported lifetime figure of 25 counted that synchronization merge. Its reconciled functional figure was 24 before the five unread-count commits.
- This ledger is documentation and is not included in either functional count. Future ledger-only maintenance commits must also be excluded.
- Progress toward the 130–170 functional-commit target: **46 / 130 minimum**.

Counting method: the post-merge functional range is `5873189..4848688`, excluding documentation and testing/quality-only commits. The six pre-base functional commits are in `5873189^2..5873189^1`, excluding the upstream-only synchronization merge. Counts come from Git reachability and reviewed contributions, not commit messages alone.

## Functional Dev4 commits

| Date | Commit | Subject | Dev4 contribution |
|---|---|---|---|
| 2026-11-26 | `b530b9732d92513c3abfa268d8a48bbf07b34b79` | `chore(maps): add MapLibre Flutter dependency` | Added MapLibre dependency and generated platform plugin registrations. |
| 2026-11-26 | `d7376704c8943180948cbc4bcb7d9da4298f3110` | `feat(maps): restore MapLibre location picker` | Restored the Maps data/domain flow, provider, location marker, and picker page. |
| 2026-11-26 | `42221ac6fec4f4a605ff7cf22b093f6ebce4b100` | `Set Maps Android minimum SDK to 24` | Raised the Android minimum SDK for the Maps implementation. |
| 2026-11-26 | `6e20dbdb1e3ef9d6f4a0b55e536a71f08c6c516c` | `Remove missing icons asset directory` | Removed the stale missing icon asset reference that prevented Flutter asset resolution. |
| 2026-11-27 | `b59568c62561e6c15aed72a152488fcf8cc50e41` | `fix(android): align MainActivity package` | Aligned Android `MainActivity` package and source location with the app package. |
| 2026-11-27 | `007d40e221279da6a15c54df0aebfd5ae975e892` | `feat(maps): add standalone map preview` | Added a standalone Maps preview entry point. |
| 2026-11-27 | `4cda958ccbc13edc6c670ba0e8494357726cf841` | `feat(maps): integrate location picker into trip form` | Connected the location picker to trip-form location selection. |
| 2026-12-04 | `cf8ce8b4d8eeee815d3311927eba48be5781d61b` | `feat(messaging): add paginated confirmed-booking chat API` | Added authorized backend conversations, persisted messages, pagination, socket rooms, migrations, and tests. |
| 2026-12-04 | `54bf3e684e8fcddd40ed4f7aef8e6d189f958a87` | `feat(messaging): integrate Flutter chat with paginated REST and sockets` | Added Flutter chat REST/socket data flow, message pagination, providers, and coverage. |
| 2026-12-04 | `16a7fdfabb20f3b5d41d9c4eea85e3dc814eac14` | `feat(notifications): add persistent notification and device token storage` | Added notification/device-token schema, models, repository operations, and tests. |
| 2026-12-04 | `0c697595724ff7273e0062a6baab90b6ef066c80` | `feat(notifications): deliver deduplicated pushes to registered devices` | Added deduplicated push delivery to registered devices with service tests. |
| 2026-12-04 | `6296a5e2b61dba9d51f47d7ddafdc148a05d73e9` | `feat(notifications): add authenticated inbox and device token APIs` | Added authenticated notification inbox and device-token endpoints. |
| 2026-12-04 | `a8ee9446eb10d8d34819e818345d3826b26febba` | `feat(notifications): notify booking participants after persisted messages` | Connected persisted messaging to booking-participant push notifications. |
| 2026-12-04 | `73936a7dc1df58eaf77c32a6943f37c014a0537f` | `feat(notifications): add Flutter inbox REST repository` | Added Flutter notification models, repository, data source, use cases, and tests. |
| 2026-12-04 | `b8bc09a0467a968e76cae3c0ef02fcdda5d80f55` | `feat(notifications): manage FCM token and message lifecycle` | Added Flutter FCM token lifecycle and notification state providers. |
| 2026-12-04 | `921cfa348f8a91831a43cb1f1620ffc86b4ecbb6` | `feat(notifications): add inbox UI and lifecycle host` | Added the notification inbox UI and its lifecycle host. |
| 2026-12-04 | `e728ff04f403d3ad5d1f15aa7e57cfad4b4f2929` | `feat(maps): persist and authorize live trip locations` | Added persisted live trip locations with participant authorization. |
| 2026-12-04 | `c5c81dd0e1f854a60509936814e4cd4f334b4896` | `feat(maps): stream authorized live trip locations over sockets` | Added authorized Socket.IO live-location streaming and socket tests. |
| 2026-12-04 | `640e227e4871ef11c9320db3eddb5a0b99116349` | `feat(maps): add GPS selection and live trip location UI` | Added Flutter GPS selection, passenger map discovery, and live location publishing UI. |
| 2026-12-04 | `0fdbfd876e53ff80e1a22ee824a862e7ab30c4cf` | `feat(integrations): install Dev4 realtime handlers at startup` | Registered Dev4 messaging and live-location realtime handlers at backend startup. |
| 2026-12-05 | `6d957b87e1b90dcbb6c5260ed4885bd2b23a503d` | `feat(messaging): add backend read receipts API and socket broadcast` | Added persisted read timestamps, authorized read API, and receipt socket broadcasts. |
| 2026-12-05 | `414fdc9b9697af02e3ff43eaa022fa021f4b05a7` | `feat(messaging): integrate Flutter read receipts and bubble status` | Added Flutter read receipts, live message status, and read-receipt coverage. |
| 2026-12-06 | `d3f91f919783cca187ee26c6fa03601262ec64c0` | `feat(messaging): harden multi-device typing presence on sockets` | Added authorized multi-device typing presence, timeout cleanup, and socket tests. |
| 2026-12-06 | `d70b94b814389c8c53facd07453b80c60af6ccfb` | `feat(messaging): integrate Flutter typing indicators` | Added Flutter typing events, lifecycle handling, UI indicators, and tests. |
| 2026-12-06 | `b29fe1d7680b557e3927df271902b291d6b735d3` | `feat(messaging): add per-conversation unread counts` | Added one grouped, authorized backend unread-count query and tests for filtering, zeros, per-user results, and read updates. |
| 2026-12-06 | `bd2742590871752da31bb2e608696e2fdfc30d5b` | `feat(messaging): map unread conversation counts` | Added a backward-compatible conversation count field, API mapping, and parsing tests. |
| 2026-12-06 | `3de6b2765c73ade135d881f50957cbb83e13b41f` | `feat(messaging): synchronize unread totals over sockets` | Added authorized conversation-room subscriptions and refreshed server counts after message/read socket events. |
| 2026-12-06 | `09041e15cafd615bccb174ef6d932d156dfbe43a` | `feat(messaging): refresh unread counts after reads` | Refreshed authoritative counts after local and socket read receipts without reloading chat messages. |
| 2026-12-06 | `42d71adcef6c4391dc501d38e6dee4ca94299287` | `feat(messaging): display unread conversation badges` | Added capped unread badges and UI coverage for new-message refresh, duplicate delivery, and read clearing. |
| 2026-12-08 | `fa1416cb9f6748defda151483dc81b0f8bbac8d4` | `feat(notifications): paginate user inbox and count unread` | Added a user-scoped stable cursor-paginated inbox and unread summary across all notifications. |
| 2026-12-08 | `cc96e35f1ee149f32a9ddb7763419487bf356191` | `test(notifications): validate paginated inbox API` | Validated inbox pagination query parameters and response metadata at the API boundary. |
| 2026-12-08 | `4c423064026ac7608a9590c9edc573b0d6e69a59` | `feat(notifications): add paginated inbox API model` | Added Flutter page metadata and cursor-based remote data mapping while retaining the legacy list API. |
| 2026-12-08 | `66478bd59b64d5799c1ac1a7d93cd6ce4c156ad9` | `feat(notifications): expose paginated inbox repository` | Added the paginated repository adapter and compatibility tests for server page metadata. |
| 2026-12-08 | `3e4d755f8e86780455ed09925f520cceb9bbcd23` | `feat(notifications): manage paginated inbox state` | Added deduplicated page state, load/retry handling, read reconciliation, and provider tests. |
| 2026-12-08 | `2fc48938f9737aeac6e39935528bee3809c5654f` | `feat(notifications): paginate inbox and show unread summary` | Added inbox pagination controls, unread summary display, refresh behavior, and widget coverage. |
| 2026-12-08 | `cc609690509bb6957cf8f008ad57571658c7aced` | `feat(db): add versioned Dev4 migration runner` | Added deterministic migration discovery, applied-migration history, MySQL advisory locking, and runner tests. |
| 2026-12-08 | `b0cf9bdcebb49de8496974be780e567e500e1836` | `feat(db): apply Dev4 migrations during initialization` | Added an explicit migrate command and invoked pending Dev4 migrations after legacy base-schema initialization. |
| 2026-12-08 | `2dc98b03557529d2ababd20b9192489603493eb0` | `fix(db): pin migration lock and reject unknown baselines` | Pinned lock and migration operations to one MySQL session and refused untracked existing Dev4 schemas. |
| 2026-12-08 | `93637333217f6e0202b2cfabfcf4a03c23044f49` | `fix(maps): preserve locations on denied access checks` | Prevented rejected or inactive-trip authorization checks from deleting stored live locations. |
| 2026-12-08 | `36ae1076b81e2e19d2a7378e1b6922b753e1928a` | `fix(maps): stop publisher when active trip changes` | Stopped the prior GPS publisher before switching an active host to a different trip. |
| 2026-12-08 | `b6451f75d6cfce40fc9335b35c93360d499f6d7a` | `fix(notifications): serialize FCM token lifecycle` | Serialized token refreshes, cleaned up failed starts, and enabled retry after initialization failure. |
| 2026-12-08 | `abb8bc973dc6a149dbf70a3acc30310f279ce8b2` | `feat(integrations): mount notification and live GPS hosts` | Registered the background FCM handler, mounted the notification host, and connected live GPS publishing to active driver trips. |
| 2026-12-08 | `0e2be7530f77c335964a996b8c3a9075bea36367` | `feat(notifications): deliver persisted events over user sockets` | Added authenticated server-selected notification rooms, persistence-first socket delivery, persistent IDs in FCM data, and real multi-session recipient-isolation coverage. |
| 2026-12-08 | `4e297ebdd83b96af448cb718b023d9ab6815b045` | `feat(maps): expose passenger active bookings for tracking` | Added the authenticated confirmed-active-booking endpoint with ownership/status filtering, API tests, and the response contract. |
| 2026-12-08 | `12a31f7b8e938cb908200ddbed1aba6af1bc4a39` | `feat(notifications): reconcile live socket inbox events` | Added the authenticated Flutter Socket.IO listener, persistent-ID reconciliation with REST/FCM, immediate inbox/unread updates, and lifecycle cleanup tests. |
| 2026-12-08 | `48486886399c449abee52f58a1237938e2984e72` | `feat(maps): add passenger live trip tracking flow` | Added API-backed active booking discovery, passenger live map subscription, reconnect location replay, dashboard entry, and coverage. |

## Testing and quality contributions (excluded from functional totals)

| Date | Commit | Subject | Contribution |
|---|---|---|---|
| 2026-12-08 | `8579039044a302d1cedceb8f528c8c23e682e916` | `test(messaging): mock typing cleanup in notification integration` | Corrected the Socket.IO mock and asserted persisted-message typing cleanup in integration coverage. |
| 2026-12-08 | `efd7c6367710479690372be0c37e0be4df45f87a` | `test(messaging): assert live two-client message delivery` | Added independent sender, recipient-session and unauthorized Socket.IO coverage for persistence-first delivery and rejoined recipients. |

## Excluded administrative commit

| Date | Commit | Subject | Reason excluded |
|---|---|---|---|
| 2026-11-27 | `7ec0edb4251b92efbc1b43146fad6cd3c4da4e7c` | `Merge remote-tracking branch 'upstream/main' into dev4/maps-messaging-notifications` | Upstream synchronization merge; not a Dev4 feature contribution. |
| 2026-12-08 | `d7ecbe7c86cf69f32e136d0a2a9529700292aba1` | `docs(db): document Dev4 migration procedures` | Migration command and operating procedure documentation. |
| 2026-12-08 | `4d56a9779c0c5fe70e123b96000ed194587e3f27` | `docs(db): describe safe Dev4 migration baseline` | Manual schema verification and adoption procedure documentation. |
