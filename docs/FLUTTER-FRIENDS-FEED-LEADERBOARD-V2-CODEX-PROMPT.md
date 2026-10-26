# CampFit Flutter Friends Feed and Leaderboard v2 Implementation Prompt

You are modifying the existing CampFit Flutter application only:

`C:\ssaad\FitnessTrackerSolution\client\CampFitnessChallengeMobileApp`

Inspect the repository before editing. Preserve its existing GetX, Dio,
Firebase authentication, Remote Config, visual design, and navigation patterns.
Do not redesign unrelated screens or replace the current networking stack.

## Objective

Implement three related mobile changes end to end:

1. Add a Friends Feed page backed only by the public Mobile BFF endpoint
   `GET /api/analytics/feed`.
2. Move the competition leaderboard screens from the legacy
   `/api/CompetitionReport/...` routes to the implemented
   `/api/v2/CompetitionReport/...` routes and consume the new server-calculated
   rank and leaderboard metrics.
3. Add recent competition group workouts to competition details using
   `GET /api/CompetitionPlayerGroupWorkout/competition/{competitionId}/recent`,
   including participant details and the authenticated player's optional
   location update flow.

Flutter must communicate only with the Mobile BFF base URL returned by
`RemoteConfig.getApiBaseUrl()`. It must never call Core or Analytics directly.

## Existing Flutter Architecture to Preserve

- `ServiceConstant.baseUrl` reads the public BFF URL from Firebase Remote
  Config.
- `BaseApiService` is the shared authenticated Dio client. It adds the Firebase
  bearer token. Reuse it rather than creating a second unauthenticated client.
- State management uses GetX controllers and observables.
- The app shell is `lib/ui/appContainer/appContainer.dart`.
- Existing leaderboard code is centered in:
  - `lib/ui/competition_detail/competition_detail_controller.dart`
  - `lib/ui/competition_detail/competition_detail_screen.dart`
  - `lib/ui/team_detail/team_detail_controller.dart`
  - `lib/model/player_score_model.dart`
  - `lib/model/competition_winner_model.dart`
  - `lib/services/service_constant.dart`
- Follow the newer repository/controller separation demonstrated by
  `TodayCoachRepository` and `TodayCoachController` where practical.

Do not trust a Flutter-supplied player ID for Friends Feed identity. The BFF
resolves the viewer from the Firebase token. Some leaderboard routes still
accept `playerId` specifically to calculate `isMyPlayer` or `isMyTeam`; for
those routes, use the authenticated player's existing locally stored CampFit
player ID.

## Shared HTTP Rules

- Base URL: `RemoteConfig.getApiBaseUrl()`.
- Authentication: `Authorization: Bearer <Firebase ID token>` is already added
  by `BaseApiService`.
- All paths below are public BFF paths and begin with `/api/`.
- All listed leaderboard GET requests have no request JSON body.
- Both rebuild POST requests also have no request JSON body. Do not send `{}`
  unless the existing Dio abstraction requires a body.
- The Friends Feed GET request has no request JSON body; its inputs are query
  parameters.
- Parse response keys using the exact casing shown below.
- Treat IDs as opaque strings in Flutter.
- Parse JSON numbers defensively from `num` before converting to `int`.
- Empty leaderboard results are `[]`, not `null`.
- Do not silently fall back to legacy endpoints after a v2 request fails.

## Canonical Leaderboard Response Models

Every player-score endpoint returns a JSON array with this item shape:

```json
[
  {
    "playerId": "11111111-1111-1111-1111-111111111111",
    "score": 420,
    "activityCount": 7,
    "teamId": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
    "teamName": "Red Team 🔥",
    "playerName": "Alex Runner 🏅",
    "playerAvatar": "https://example.test/player.png",
    "workoutDaysCount": 2,
    "warningsCount": 0,
    "isMyPlayer": true,
    "status": "active",
    "isSubscribed": true,
    "totalScore": 420,
    "totalDuration": 185,
    "totalWorkouts": 6,
    "rank": 3,
    "totalCaloriesBurned": 1650,
    "maxStreakDays": 5,
    "maxGroupExercisePlayerCount": 8,
    "maxGroupExerciseBonusPoints": 25,
    "totalJoinedGroupExercise": 3
  }
]
```

`teamId` can be `null`. Strings are expected to be non-null but Flutter should
still tolerate null or missing legacy data by using safe defaults.

Every team-score endpoint returns a JSON array with this item shape:

```json
[
  {
    "teamId": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
    "score": 175,
    "teamName": "Red Team 🔥",
    "teamAvatar": "https://example.test/team.png",
    "teamPlayerCount": 12,
    "isMyTeam": true,
    "attack": 2,
    "defeat": 1,
    "playerIds": [
      "11111111-1111-1111-1111-111111111111",
      "22222222-2222-2222-2222-222222222222"
    ],
    "activeTotalScore": 525,
    "activePlayerCount": 3
  }
]
```

Team responses are ordered by `score` descending and then `teamName`. There is
currently no team `rank` property. If the UI displays a team rank, derive it
from the server response order. `isMyTeam` is meaningful when the selected
route includes `/player/{playerId}`. `playerIds` includes active registered team
members, including players without a leaderboard row.

Winner endpoints return this shape when a winner is available:

```json
{
  "teamId": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
  "score": 175,
  "teamName": "Red Team 🔥",
  "isAvailable": true,
  "topPlayers": [
    {
      "playerId": "11111111-1111-1111-1111-111111111111",
      "score": 420,
      "activityCount": 7,
      "teamId": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
      "teamName": "Red Team 🔥",
      "playerName": "Alex Runner 🏅",
      "playerAvatar": "https://example.test/player.png",
      "workoutDaysCount": 2,
      "warningsCount": 0,
      "isMyPlayer": false,
      "status": "active",
      "isSubscribed": true,
      "totalScore": 420,
      "totalDuration": 185,
      "totalWorkouts": 6,
      "rank": 1,
      "totalCaloriesBurned": 1650,
      "maxStreakDays": 5,
      "maxGroupExercisePlayerCount": 8,
      "maxGroupExerciseBonusPoints": 25,
      "totalJoinedGroupExercise": 3
    }
  ]
}
```

When no positive winning score exists, expect:

```json
{
  "teamId": null,
  "score": 0,
  "teamName": "Not Available",
  "isAvailable": false,
  "topPlayers": null
}
```

## Complete `/api/v2/CompetitionReport` BFF Contract

The table below is exhaustive for the currently implemented v2 controller.
`Request JSON` is `none` for every route.

| Method | BFF path | Request JSON | Expected success response |
| --- | --- | --- | --- |
| GET | `/api/v2/CompetitionReport/PlayerScore/week/{weekId}` | none | `200`, player-score array |
| GET | `/api/v2/CompetitionReport/PlayerScore/week/{weekId}/player/{playerId}` | none | `200`, player-score array with matching `isMyPlayer` |
| GET | `/api/v2/CompetitionReport/PlayerScore/week/{weekId}/team/{teamId}/player/{playerId}` | none | `200`, team-filtered player-score array with matching `isMyPlayer` |
| GET | `/api/v2/CompetitionReport/PlayerScore/week/{weekId}/team/{teamId}` | none | `200`, team-filtered player-score array |
| GET | `/api/v2/CompetitionReport/PlayerScore/competition/{competitionId}` | none | `200`, player-score array |
| GET | `/api/v2/CompetitionReport/PlayerScore/competition/{competitionId}/player/{playerId}` | none | `200`, player-score array with matching `isMyPlayer` |
| GET | `/api/v2/CompetitionReport/PlayerScore/competition/{competitionId}/team/{teamId}/player/{playerId}` | none | `200`, team-filtered player-score array with matching `isMyPlayer` |
| GET | `/api/v2/CompetitionReport/PlayerScore/competition/{competitionId}/team/{teamId}` | none | `200`, team-filtered player-score array |
| GET | `/api/v2/CompetitionReport/PlayerScore/competition/{competitionId}/range/player/{playerId}` | none | `200`, player-score array containing up to five ranks before and after the player |
| GET | `/api/v2/CompetitionReport/PlayerScore/competition/{competitionId}/top100` | none | `200`, at most 100 ranked player-score items |
| GET | `/api/v2/CompetitionReport/TeamScore/week/{weekId}` | none | `200`, team-score array |
| GET | `/api/v2/CompetitionReport/TeamScore/week/{weekId}/player/{playerId}` | none | `200`, team-score array with matching `isMyTeam` |
| GET | `/api/v2/CompetitionReport/TeamScore/week/{weekId}/team/{teamName}` | none | `200`, team-score array filtered case-insensitively by team name |
| GET | `/api/v2/CompetitionReport/TeamScore/week/{weekId}/team/{teamName}/player/{playerId}` | none | `200`, filtered team-score array with matching `isMyTeam` |
| GET | `/api/v2/CompetitionReport/TeamScore/competition/{competitionId}` | none | `200`, team-score array |
| GET | `/api/v2/CompetitionReport/TeamScore/competition/{competitionId}/player/{playerId}` | none | `200`, team-score array with matching `isMyTeam` |
| GET | `/api/v2/CompetitionReport/TeamScore/competition/{competitionId}/team/{teamName}` | none | `200`, team-score array filtered case-insensitively by team name |
| GET | `/api/v2/CompetitionReport/TeamScore/competition/{competitionId}/team/{teamName}/player/{playerId}` | none | `200`, filtered team-score array with matching `isMyTeam` |
| GET | `/api/v2/CompetitionReport/winnerbyweek/{weekId}` | none | `200`, winner object |
| GET | `/api/v2/CompetitionReport/winnerbycompetition/{competitionId}` | none | `200`, winner object |
| POST | `/api/v2/CompetitionReport/leaderboard/rebuild/competition/{competitionId}/week/{competitionWeekId}` | none | `200`, week rebuild result; admin role required |
| POST | `/api/v2/CompetitionReport/leaderboard/rebuild/competition/{competitionId}` | none | `200`, competition rebuild result; admin role required |

Week rebuild response:

```json
{
  "competitionId": "99999999-9999-9999-9999-999999999999",
  "competitionWeekId": "88888888-8888-8888-8888-888888888888",
  "rowCount": 42
}
```

Competition rebuild response:

```json
{
  "competitionId": "99999999-9999-9999-9999-999999999999",
  "rowCount": 168
}
```

The rebuild routes require the Firebase `admin` custom claim. Do not expose
rebuild controls in the normal member UI. If an existing admin-only UI is
present, integration is optional; otherwise implement typed repository methods
and tests but leave them unused by member screens. A non-admin should receive
`403`.

### Leaderboard Semantics Flutter Must Preserve

- Player `rank` is calculated by the server. Never recalculate score rank from
  the client list index.
- Player order is `score` descending, then `playerName`, then `playerId`.
- The range endpoint returns ranks `[playerRank - 5, playerRank + 5]`, bounded by
  available rows. It returns `[]` when the player is not ranked.
- The top-100 endpoint excludes players without score rows and returns at most
  100 items.
- Team-filtered player endpoints include registered team members even when they
  currently have zero score.
- Competition-level player data includes inactive and active competition
  activities in player totals.
- Team score calculations use only active competition activities. Do not try to
  reproduce or adjust this business rule in Flutter.
- For a currently active competition week, competition-level routes represent
  that active week. Otherwise they aggregate non-orientation competition weeks.
- Team names can contain spaces, emoji, or punctuation. Always encode
  `{teamName}` with `Uri.encodeComponent` when constructing a path.
- Prefer comparing `playerId` with the authenticated CampFit player ID for
  player highlighting. Use the `/player/{playerId}` team routes so the server
  also supplies `isMyTeam`.

## Friends Feed BFF Contract

### First Page

```http
GET /api/analytics/feed?limit=30
```

Request JSON body: none.

`competitionId` is optional. When omitted, the BFF/Analytics path resolves the
authenticated player's current competition. Do not add `playerId` to this
request.

### Competition-Specific First Page

```http
GET /api/analytics/feed?competitionId={competitionId}&limit=30
```

Request JSON body: none.

### Next Page

```http
GET /api/analytics/feed?competitionId={competitionId}&limit=30&cursor={nextCursor}
```

Request JSON body: none. Treat `nextCursor` as opaque. Pass it through Dio as a
query parameter; never decode, edit, or concatenate it manually.

`limit` defaults to 30, must be between 1 and 50, and should remain 30 in the
mobile UI.

### Expected Feed Response JSON

The response is one page containing any combination of the three supported
card types:

```json
{
  "items": [
    {
      "id": "10000000-0000-0000-0000-000000000001",
      "feedType": "WORKOUT",
      "competitionId": "99999999-9999-9999-9999-999999999999",
      "competitionWeekId": "88888888-8888-8888-8888-888888888888",
      "actorPlayerId": "11111111-1111-1111-1111-111111111111",
      "actorFirstName": "Alex",
      "actorLastName": "Runner",
      "actorDisplayName": "Alex Runner",
      "actorAvatarUrl": "https://cdn.example/players/alex-runner.png",
      "actorTeamId": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
      "workoutId": 42,
      "structuredData": {
        "activity": {
          "activity_type": "Running",
          "duration_minutes": 30,
          "hr_zone": 3,
          "score": 45,
          "bonus_points": 5,
          "group_exercise_bonus_points": 10,
          "group_exercise_player_count": 4,
          "final_score": 60
        },
        "playerProgress": {
          "streak_days": 5
        },
        "actor": {
          "playerId": "11111111-1111-1111-1111-111111111111",
          "firstName": "Alex",
          "lastName": "Runner",
          "displayName": "Alex Runner",
          "avatarUrl": "https://cdn.example/players/alex-runner.png"
        },
        "sourceEventType": "WORKOUT_SUBMITTED",
        "groupExercise": {
          "playerCount": 4,
          "bonusPoints": 10
        },
        "scoreAdjustment": {
          "score": 45,
          "bonusPoints": 5,
          "finalScore": 60,
          "kind": "SCORE_ADJUSTED"
        }
      },
      "aiMessage": "Running completed for 30 minutes.",
      "occurredAt": "2026-10-09T14:30:00Z",
      "createdAt": "2026-10-09T14:30:01Z",
      "updatedAt": "2026-10-09T14:35:00Z",
      "presentation": {
        "actor": "You"
      }
    },
    {
      "id": "10000000-0000-0000-0000-000000000002",
      "feedType": "PLAYER_COMPETITION_PROGRESS",
      "competitionId": "99999999-9999-9999-9999-999999999999",
      "competitionWeekId": "88888888-8888-8888-8888-888888888888",
      "actorPlayerId": "22222222-2222-2222-2222-222222222222",
      "actorFirstName": "Jamie",
      "actorLastName": "Walker",
      "actorDisplayName": "Jamie Walker",
      "actorAvatarUrl": "https://cdn.example/players/jamie-walker.png",
      "actorTeamId": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
      "workoutId": null,
      "structuredData": {
        "displayName": "Jamie Walker",
        "rank": {
          "previous": 8,
          "current": 3
        },
        "score": {
          "previous": 210,
          "current": 320,
          "delta": 110
        }
      },
      "aiMessage": "Jamie Walker is now #3.",
      "occurredAt": "2026-10-09T14:20:00Z",
      "createdAt": "2026-10-09T14:20:01Z",
      "updatedAt": "2026-10-09T14:20:01Z",
      "presentation": {
        "actor": "Jamie Walker"
      }
    },
    {
      "id": "10000000-0000-0000-0000-000000000003",
      "feedType": "TEAM_COMPETITION_PROGRESS",
      "competitionId": "99999999-9999-9999-9999-999999999999",
      "competitionWeekId": "88888888-8888-8888-8888-888888888888",
      "actorPlayerId": null,
      "actorFirstName": null,
      "actorLastName": null,
      "actorDisplayName": null,
      "actorAvatarUrl": null,
      "actorTeamId": "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb",
      "workoutId": null,
      "structuredData": {
        "displayName": "Blue Team",
        "rank": {
          "previous": 3,
          "current": 2
        },
        "score": {
          "previous": 140,
          "current": 175,
          "delta": 35
        }
      },
      "aiMessage": "Blue Team is now #2.",
      "occurredAt": "2026-10-09T14:10:00Z",
      "createdAt": "2026-10-09T14:10:01Z",
      "updatedAt": "2026-10-09T14:10:01Z",
      "presentation": {
        "actor": "Blue Team"
      }
    }
  ],
  "nextCursor": "eyJjcmVhdGVkQXQiOiIyMDI2LTEwLTA5VDE0OjEwOjAxWiIsImlkIjoiLi4uIn0",
  "hasMore": true
}
```

Notes for parsing:

- `feedType` values currently are `WORKOUT`,
  `PLAYER_COMPETITION_PROGRESS`, and `TEAM_COMPETITION_PROGRESS`.
- Add an `unknown` fallback so a future feed type does not crash the app.
- `structuredData` is authoritative. `aiMessage` is optional presentation text
  and can be `null`.
- Preserve `actorPlayerId`, `actorFirstName`, `actorLastName`,
  `actorDisplayName`, and `actorAvatarUrl` as typed fields. Do not parse a name
  or avatar from `aiMessage`.
- `presentation.actor` is supplied by the BFF. It is `You` when
  `actorPlayerId` matches the authenticated player; otherwise it is a safe
  display name or `CampFit member`.
- Workout `structuredData.activity` and `playerProgress` currently contain
  snake_case fields. Other structured sections use the camelCase shown above.
  Parse both deliberately; do not globally recase arbitrary JSON.
- `groupExercise` and `scoreAdjustment` are optional workout enrichments and
  may be absent.
- Every ID except `id`, `competitionId`, and the relevant actor ID may be null
  as shown by the model.
- Parse timestamps as UTC-aware `DateTime` values and display them in local
  device time. The existing `timeago` package can be used.
- The server orders cards by `createdAt DESC, id DESC`. Preserve response order.
  Do not resort by `updatedAt` or `occurredAt`; enrichment must not move an old
  card to the top.
- When `hasMore` is `false`, `nextCursor` is normally `null`.

Expected errors include:

```json
{ "error": "limit must be between 1 and 50." }
```

```json
{ "detail": "Invalid feed cursor" }
```

```json
{ "detail": "No active competition was found for the authenticated player" }
```

The BFF can also return `401` for a missing/invalid Firebase token and `502` if
player identity resolution or Analytics is unavailable. Use the existing
application error handling and provide a retry action.

## Required Flutter Implementation

### 1. Endpoint Constants and Repositories

Update `ServiceConstant` with clear v2 and feed base paths. Avoid constructing
URLs by duplicating `/api/` or the BFF hostname.

Create a leaderboard v2 repository or equivalent typed service that supports
all 22 routes above. The member UI must actively use at least:

- competition player scores with `/player/{playerId}`;
- week player scores with `/player/{playerId}`;
- competition and week team scores with `/player/{playerId}`;
- competition and week team-filtered player scores;
- top 100 players;
- player rank range;
- winner by competition and winner by week.

Create a Friends Feed repository using `BaseApiService.instance.get` and typed
models. Do not load the feed during application startup. Fetch only when the
Friends Feed page is opened.

### 2. Leaderboard Models

Update or safely extend `PlayerScoreModel` to parse and serialize:

- `rank`
- `isSubscribed`
- `totalScore`
- `totalCaloriesBurned`
- `maxStreakDays`
- `maxGroupExercisePlayerCount`
- `maxGroupExerciseBonusPoints`
- `totalJoinedGroupExercise`

Preserve all existing fields and screens.

Update `TeamReportData` to parse and serialize:

- `teamPlayerCount`
- `playerIds`
- `activeTotalScore`
- `activePlayerCount`

Keep `isMyTeam`, `attack`, and `defeat`.

Update `CompetitionWinnerModel` so `topPlayers: null` is safe and the nested
player objects retain all v2 fields.

### 3. Existing Leaderboard Screens

Replace legacy endpoint calls in the competition and team detail controllers
with v2 routes. Preserve existing loading, score/workout/duration tabs, owner
controls, and navigation.

- For the score leaderboard, display `PlayerScoreModel.rank` supplied by Core,
  not `index + 1`.
- Client-side sorting for separate workout-count or duration views may remain,
  but do not overwrite the authoritative score rank.
- Use the player-specific team-score route and highlight the item where
  `isMyTeam == true`.
- Continue highlighting the current player by `playerId`; do not depend solely
  on `isMyPlayer` when using top-100 or range responses.
- Add an efficient top-100 leaderboard load.
- Add an "Around you" section or action backed by the range endpoint. It should
  render the returned server ranks without loading the entire leaderboard.
- When the current player is already visible in top 100, avoid showing a
  duplicate in "Around you" or clearly separate the section and deduplicate by
  `playerId`.
- Use the v2 winner endpoints without changing the existing winner UI unless
  needed for null safety.
- Team detail routes use `teamId`; team summary filter routes use encoded
  `teamName`. Do not interchange them.

### 4. Friends Feed Models

Add strongly typed models for:

- `FriendsFeedPage`
- `FriendsFeedItem`
- `FriendsFeedType` with an unknown value
- `FeedPresentation`
- workout activity/player-progress data
- player/team rank and score-change data
- optional group-exercise and score-adjustment data

Each `FriendsFeedItem` must expose nullable `actorPlayerId`, `actorFirstName`,
`actorLastName`, `actorDisplayName`, and `actorAvatarUrl`. Keep
`presentation.actor` for backward compatibility, but derive the visible player
label in Flutter as follows:

1. If `actorPlayerId` equals the authenticated current player's ID, show
   `You`.
2. Otherwise, join non-empty `actorFirstName` and `actorLastName` with one
   space.
3. If both typed name fields are absent, fall back to `actorDisplayName`.
4. If no name is available, show `CampFit member`.

Render `actorAvatarUrl` with the application's cached/network image component.
Use the existing neutral player placeholder for null, blank, invalid, or failed
avatar URLs. Never block the card or fail the page because an avatar cannot be
loaded.

Do not make the UI parse prose in `aiMessage` to recover scores, ranks,
duration, activity type, or actor identity.

### 5. Friends Feed Controller and Pagination

Add a GetX controller with explicit initial-loading, content, empty, loading
more, and error states.

- Initial request: `limit=30`, cursor omitted.
- Trigger the next request when approximately five cards remain.
- Pass `nextCursor` unchanged.
- Append new items in response order.
- Deduplicate by feed item `id` across pages.
- Prevent concurrent next-page requests.
- Stop when `hasMore == false`.
- Pull-to-refresh must clear items, cursor, and error state and reload page one.
- A failed next page must retain already loaded cards and expose a retry affordance.
- Dispose the scroll controller and cancel obsolete requests where supported.
- Do not cache the entire feed indefinitely and do not fetch all pages eagerly.

### 6. Friends Feed Page

Create a dedicated, responsive Friends Feed page and integrate it as a
first-class app-shell destination:

- Add `Feed` to `ContainerSelection`.
- Add a fifth bottom navigation destination, preferably between Home and
  Workouts, using a clear feed/activity icon.
- Add a matching drawer item.
- Preserve the existing Home, Workouts, Competition, and Profile behavior.
- Use cards that visually distinguish workout, player progress, and team
  progress without introducing a conflicting design system.
- Show the player avatar, the Flutter-derived player label, relative event
  time, and structured details. Team-only cards may use the existing team
  presentation without a player avatar.
- Provide loading skeletons or a focused progress state, empty state, initial
  error/retry state, footer loading state, and footer retry state.
- Use semantic labels, adequate touch targets, text scaling, and color contrast.
- Do not display raw JSON or internal event names to users.

Suggested card content:

- `WORKOUT`: actor, activity type, duration, final score, streak, and optional
  group-exercise bonus.
- `PLAYER_COMPETITION_PROGRESS`: actor/display name, previous/current rank,
  score delta, and current score.
- `TEAM_COMPETITION_PROGRESS`: team name, previous/current rank, score delta,
  and current score.

Show non-empty `aiMessage` as the feed text. When it is null or blank, render a
short deterministic fallback from `feedType` and `structuredData`. Do not send
another AI request from Flutter. Structured values control the layout and
labels, and the app must never parse the text to recover identity, score, rank,
duration, or activity data.

Add Flutter tests covering another player's full name and avatar, the current
player rendered as `You`, missing first/last-name fallback, missing/broken avatar
fallback, visible `aiMessage`, null `aiMessage`, and unchanged cursor pagination.

## Competition Group Workouts Extension

This section extends the existing Friends Feed and Leaderboard v2 work. It is a
new UI feature and must not replace or break existing competition details,
Friends Feed, or leaderboard behavior.

### Public BFF API Contract

Flutter must call these paths through the public Mobile BFF using the existing
authenticated `BaseApiService`. Never call Core directly.

#### Load Recent Group Workouts

```http
GET /api/CompetitionPlayerGroupWorkout/competition/{competitionId}/recent
Authorization: Bearer <Firebase ID token>
```

Request JSON body: none.

For an active competition, the server returns only group-workout participants
from the active week. For an inactive competition, it returns all recorded
group-workout participants for that competition. Rows are ordered by
`createdOn DESC`, then `id DESC`.

The response is a flat participant array, not a nested group array:

```json
[
  {
    "id": "31000000-0000-0000-0000-000000000001",
    "groupWorkoutId": "32000000-0000-0000-0000-000000000001",
    "playerId": "97fdbac1-fb23-44ba-9128-ca4e3a5588fc",
    "competitionId": "f34f8aa7-4f7e-4715-a937-027d877ee48a",
    "weekId": "e01dfad3-5d2b-49a5-9d2a-773e5d0b0ee8",
    "teamId": "781fa19b-efb9-4a6a-8d85-a53ea98c17bf",
    "playerActivityId": 101,
    "competitionActivityId": "33000000-0000-0000-0000-000000000001",
    "groupExercisePlayerCount": 2,
    "groupExerciseBonusPoints": 10,
    "isCrossTeam": false,
    "groupStartedOn": "2026-10-24T14:30:00Z",
    "groupEndedOn": "2026-10-24T14:32:00Z",
    "createdOn": "2026-10-24T14:30:00Z",
    "createdOnLocalTime": "2026-10-24T10:30:00",
    "playerFirstName": "Alex",
    "playerLastName": "Runner",
    "playerDisplayName": "Alex Runner",
    "playerAvatarUrl": "https://cdn.example/players/alex.png",
    "latitude": null,
    "longitude": null,
    "locationAccuracyMeters": null,
    "locationCapturedOn": null,
    "locationSource": null
  }
]
```

Types and nullability:

- IDs are strings containing UUIDs; `playerActivityId` is an integer.
- Player/group counts and bonus points are integers.
- `isCrossTeam` is a boolean.
- Group and activity timestamps are date-time strings.
- `createdOnLocalTime`, coordinates, accuracy, location timestamp, and location
  source can be null.
- Profile strings are expected to be non-null, but parsing must still use safe
  defaults for legacy data.

#### Update My Participant Location

```http
PUT /api/CompetitionPlayerGroupWorkout/competition-activity/{competitionActivityId}/location
Authorization: Bearer <Firebase ID token>
Content-Type: application/json
```

```json
{
  "latitude": 42.3601,
  "longitude": -71.0589,
  "accuracyMeters": 12.5,
  "capturedOn": "2026-10-24T14:30:00Z",
  "source": "flutter"
}
```

`latitude` and `longitude` are required. `accuracyMeters`, `capturedOn`, and
`source` are optional. Latitude must be from -90 through 90, longitude from
-180 through 180, accuracy from 0 through 100000, and source has a maximum
length of 50.

The path must use `competitionActivityId` from the authenticated player's own
participant row. Do not send `playerId`: Core resolves and verifies ownership
from the Firebase token. A successful response is the complete participant DTO
with its location fields populated.

Handle these outcomes:

- `200`: replace the matching participant in controller state and rebuild the
  grouped presentation.
- `400`: show validation failure without discarding loaded workouts.
- `401`: use the existing authentication/session handling.
- `404`: the row does not belong to the authenticated player or is no longer
  available; refresh the group-workout list.
- `500`: retain existing data and offer retry.

### Models and Grouping

Add a strongly typed participant model containing every response field above.
Add a client presentation model for one group workout. Do not require the API
to return a nested shape.

Build presentation groups as follows:

1. Group response rows by `groupWorkoutId`.
2. Defensively deduplicate each group by `playerId`; the server already
   guarantees one credited row per player, but malformed duplicate rows must
   not render twice.
3. Order participants consistently by `createdOn`, then display name.
4. Order groups newest first using `groupEndedOn`; fall back to the maximum
   participant `createdOn` if needed.
5. Use `groupExercisePlayerCount` as the authoritative credited count. Do not
   recalculate bonus points or group eligibility in Flutter.

### Competition Details UI

Add a `Recent group workouts` section to the existing competition details page.
Load it when that page opens or its competition changes, not at application
startup.

- Show at most the three newest group workouts on competition details.
- Each summary row uses a compact overlapping avatar stack. Provide a fallback
  avatar for missing or invalid image URLs.
- Show the credited player count on the right side of the row.
- Include useful secondary context such as relative group time, same-team versus
  cross-team, or bonus points without overcrowding the row.
- If more than three groups exist, show a `Show more` action that opens a
  dedicated subpage containing the complete grouped list.
- Provide loading, empty, error/retry, and refresh states consistent with the
  existing competition UI.
- Do not show a `Show more` action when there are three or fewer groups.

Tapping a group row opens a group-workout detail view. Display all distinct
participants with avatar and `playerDisplayName`. If a participant's
`playerId` equals the authenticated CampFit player ID, visually highlight that
row and label it `You`; do not rely on comparing display names. Preserve the
real display name as supporting text where the design permits.

### Player Location Workflow

Location is optional and privacy-sensitive. Do not request permission or read
location merely because competition details or a group list was opened.

On the group-workout detail view:

1. Find the participant whose `playerId` equals the authenticated player's
   CampFit player ID.
2. Offer `Add workout location` only when that participant exists and either
   `latitude` or `longitude` is null.
3. Trigger location permission and capture only after an explicit user action.
   Reuse the app's existing location/permission abstraction. If none exists,
   add the smallest maintained Flutter dependency consistent with the project.
4. Prefer a consented position retained at workout submission time. If only the
   current position is available later, clearly tell the user it is the current
   capture and send its real `capturedOn` timestamp; never present it as a
   verified historical workout position.
5. Handle denied, denied-forever, disabled-service, timeout, and low-accuracy
   outcomes without blocking the rest of the group details.
6. Call the owner-only PUT using that row's `competitionActivityId`, not its
   `id`, `playerActivityId`, or `playerId`.
7. Send UTC ISO-8601 `capturedOn`, reported accuracy when available, and
   `source: "flutter"`.
8. Disable duplicate submissions while the request is running. On success,
   update local state from the returned DTO so the action disappears.

Never provide controls for changing another participant's location. Do not log
coordinates, include them in analytics events, or persist them in an unsecured
local cache. No map is required in this implementation, but preserve the typed
location fields for the planned map feature.

### Required iOS and Android Location Configuration

Inspect the Flutter repository again before editing because signing and plugin
configuration may have changed. At the time this prompt was prepared:

- `permission_handler: ^12.0.0+1` is already present.
- There is no package that retrieves device coordinates. Add a compatible,
  maintained coordinate provider such as `geolocator`; do not assume
  `permission_handler` can return latitude and longitude.
- `android/app/src/main/AndroidManifest.xml` already declares
  `ACCESS_COARSE_LOCATION` and `ACCESS_FINE_LOCATION`.
- `ios/Runner/Info.plist` does not contain a location usage description.
- `HealthDataRepository._requestLocationPermission()` intentionally returns on
  iOS. Do not reuse that private method unchanged. Introduce a focused location
  service/repository that supports both platforms and remains independent from
  health-data authorization.

Only foreground, user-initiated location access is required. Do not implement
continuous tracking, geofencing, background location, or a foreground location
service.

#### iOS Project Updates

Add this key to `ios/Runner/Info.plist` with clear product-specific wording:

```xml
<key>NSLocationWhenInUseUsageDescription</key>
<string>CampFit uses your location only when you choose to attach it to a group workout so participants can view that workout on the competition map.</string>
```

Requirements:

- Request `Permission.locationWhenInUse`, not Always authorization.
- Do not add `NSLocationAlwaysAndWhenInUseUsageDescription`.
- Do not enable the Xcode Background Modes location capability.
- Do not add a location entitlement to `Runner.entitlements` or
  `RunnerDebug.entitlements`; foreground Core Location does not need one.
- Because this project uses CocoaPods for `permission_handler`, update the
  existing `post_install` block in `ios/Podfile` so every build configuration
  includes `PERMISSION_LOCATION_WHENINUSE=1` in
  `GCC_PREPROCESSOR_DEFINITIONS`. Preserve `$(inherited)` and the existing iOS
  15 deployment-target logic. Prefer the narrow When-in-Use macro over the
  broader `PERMISSION_LOCATION=1` macro.
- After changing `Info.plist`, `Podfile`, or dependencies, run `flutter pub get`,
  reinstall pods on macOS, clean derived build artifacts if necessary, and
  rebuild. Never edit generated files under `ios/Pods`.
- Request permission only while the app is foregrounded and immediately after
  the user chooses `Add workout location`.
- Handle `Allow Once`, `Allow While Using App`, `Don't Allow`, restricted
  access, disabled Location Services, and reduced-accuracy authorization.
- If reduced accuracy is sufficient, accept it and send the reported accuracy.
  If the map feature genuinely requires precision, explain why before asking
  the user to enable Precise Location; never block unrelated competition UI.

Suggested CocoaPods shape; merge this into the existing loop rather than
replacing the current `post_install` block:

```ruby
target.build_configurations.each do |config|
  config.build_settings['GCC_PREPROCESSOR_DEFINITIONS'] ||= ['$(inherited)']
  config.build_settings['GCC_PREPROCESSOR_DEFINITIONS'] <<
    'PERMISSION_LOCATION_WHENINUSE=1'
end
```

Make this idempotent if the project can run `pod install` repeatedly; do not
append duplicate definitions.

#### Android Project Updates

Keep these declarations in `android/app/src/main/AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
```

Requirements:

- Do not add `ACCESS_BACKGROUND_LOCATION`.
- Do not add `FOREGROUND_SERVICE_LOCATION` or a location foreground service.
- Request location at runtime only after the explicit user action. Show an
  in-app rationale first when Android indicates one is appropriate.
- On Android 12 and later, users can grant approximate location even when fine
  location is declared. Support approximate results and preserve the provider's
  accuracy value. If precise location is essential, explain the benefit and
  allow the user to decline without breaking the group-workout list.
- Handle denied, permanently denied, restricted, and disabled-location-service
  states. Offer an explicit Settings action only for states that cannot be
  requested again; do not open Settings automatically.
- Confirm the release merged manifest contains coarse/fine foreground location
  and does not acquire background location through a transitive dependency.
- The current app uses `minSdk 26`, `compileSdk 35`, and `targetSdk 36`. Preserve
  the repository's configured values unless the installed Flutter/Android
  toolchain requires a separately reviewed upgrade.

#### Location Service Behavior

Create one injectable Flutter location abstraction so controllers and widgets
do not call platform plugins directly. Its one-shot operation must:

1. Confirm that device Location Services are enabled.
2. Check current When-in-Use/foreground permission.
3. Present the product rationale and request permission only when needed.
4. Obtain one current position with a finite timeout and appropriate accuracy;
   stop listening immediately afterward.
5. Return latitude, longitude, provider accuracy, and capture time without
   writing them to logs, analytics, Crashlytics breadcrumbs, or persistent
   local storage.
6. Convert the capture time to UTC ISO-8601 for the BFF request.
7. Expose typed denied, permanently-denied, service-disabled, timeout, and
   provider-failure results for the UI.

Do not silently reuse a stale cached position as the workout position. If the
chosen provider can return a cached result, require an explicit maximum age and
label it accurately. Prefer any consented workout-time position retained by the
existing workout-submission flow; otherwise tell the user that the current
position and current capture time are being attached.

### Store Privacy, Signing, and Certificate Checklist

Location is sent to CampFit servers and stored against an authenticated group
workout, so this is off-device collection linked to a player. Complete the
store/privacy work before production release.

#### Apple App Store and Signing

- Update the privacy policy and App Store Connect App Privacy answers to reflect
  the actual collection, retention, visibility, deletion, and sharing of
  location. Latitude/longitude with at least three decimal places is Apple's
  `Precise Location` category. Declare whether it is linked to the user's
  identity and that its purpose is App Functionality; do not mark it as
  tracking unless CampFit actually uses it for cross-company tracking.
- Verify the purpose string appears correctly in the archived app and matches
  the behavior described in App Store Connect and the privacy policy.
- Adding foreground location and an `Info.plist` usage description does not add
  an App ID capability and by itself does not require a new Apple certificate or
  provisioning profile.
- This project currently uses bundle ID `com.camp.fitness.campFitness`, Apple
  team `AT5B9JBC8Y`, automatic signing for development configurations, and the
  manual Release profile `CampFitness_AppStore_Profile`. Preserve those values
  unless the repository owner explicitly changes them.
- Before release, verify the Apple Distribution certificate and App Store
  provisioning profile are valid and contain the expected App ID and signing
  certificate. Do not revoke a still-valid certificate merely for this feature.
- If the distribution certificate expired or must be rotated, create the new
  Apple Distribution certificate with its private key, export it as a
  password-protected `.p12`, and regenerate/download the App Store provisioning
  profile if it is expired, invalid, or references the old certificate. Keep
  the profile name aligned with the Xcode Release setting, or update that
  setting deliberately.
- When signing assets change, update the existing GitHub Actions secrets used by
  `.github/workflows/build-deploy-ios.yml`:
  `APPSTORE_CERT_BASE64`, `APPSTORE_CERT_PASSWORD`, and
  `APPSTORE_PROFILE_PROVISION_BASE64`. Rotate
  `APPSTORE_KEYCHAIN_PASSWORD` only when intentionally changing the temporary
  CI keychain password. Never commit `.p12`, `.mobileprovision`, or passwords.
- Validate the imported identity and profile in CI, archive with the Release
  configuration, and upload a TestFlight build. Test the permission prompt and
  location PUT on a physical iPhone before App Store submission.

#### Google Play and Android Signing

- Update the Google Play Data safety form and privacy policy to describe the
  actual location collection. Because the request sends latitude/longitude,
  review both Approximate and Precise Location declarations, whether data is
  linked to a player, whether collection is optional, its App Functionality
  purpose, retention/deletion, security in transit, and any sharing.
- Foreground coarse/fine permission does not require a new Android signing key,
  upload certificate, Firebase configuration, or Play service account.
- Keep using the existing release keystore and GitHub secrets:
  `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, and `KEY_PASSWORD`.
  Never generate a replacement keystore simply because manifest permissions
  changed. With Play App Signing, signing continuity must be preserved.
- If the upload key is lost or compromised, follow the Google Play Console
  upload-key reset process first; only then update the GitHub secrets and verify
  the new certificate fingerprint. Do not replace the app-signing key locally.
- No Google Play background-location declaration should be added because this
  feature must not request background location.
- Build a signed release AAB and test an internal-track installation on a
  physical Android device, including approximate-only, precise, denial,
  permanently denied, and Location Services disabled cases.

#### Backend and Telemetry Privacy Gate

The location PUT traverses both BFF and Core. Before production release, verify
that HTTP body telemetry in both services excludes or redacts
`/api/CompetitionPlayerGroupWorkout/competition-activity/*/location`. The JSON
payload contains coordinates within its first 200 characters, so preview body
capture must not send it to Application Insights. This is a release blocker,
even though the backend redaction change is outside this Flutter task.

Official references to re-check at implementation/release time:

- Apple Core Location authorization:
  `https://developer.apple.com/documentation/CoreLocation/requesting-authorization-to-use-location-services`
- Apple App Privacy details:
  `https://developer.apple.com/app-store/app-privacy-details/`
- Android location permissions:
  `https://developer.android.com/develop/sensors-and-location/location/permissions`
- Google Play Data safety:
  `https://support.google.com/googleplay/android-developer/answer/10787469`
- `permission_handler` platform setup:
  `https://github.com/Baseflow/flutter-permission-handler/blob/main/permission_handler/README.md`

## Tests

Add focused automated tests using the project's current Flutter test tooling.
Do not add a code-generation dependency solely for these models.

Required coverage:

1. Parse the complete player leaderboard response, including rank, calories,
   streak, group-exercise metrics, and nullable team ID.
2. Parse the complete team leaderboard response, including player IDs and
   active score/player fields.
3. Parse available and unavailable winner responses.
4. Verify v2 route construction for competition, week, team ID, encoded team
   name, range, top 100, winner, and rebuild paths.
5. Verify normal member UI never calls rebuild endpoints.
6. Parse all three feed card types and optional/null fields.
7. Preserve unknown feed types without throwing.
8. Verify initial feed request sends `limit=30`, sends no player ID, and omits
   cursor.
9. Verify the next page sends the opaque cursor and appends in response order.
10. Verify duplicate IDs across pages are not rendered twice.
11. Verify `hasMore=false` prevents additional calls.
12. Verify pull-to-refresh resets pagination.
13. Verify next-page failure retains existing cards and can retry.
14. Verify the score leaderboard renders the API `rank` rather than list index.
15. Verify existing screens and `today_coach_response_test.dart` remain green.
16. Parse the complete group-workout participant DTO, including nullable
    location fields.
17. Verify the group-workout GET route uses the BFF and has no request body.
18. Verify flat participants are grouped by `groupWorkoutId`, deduplicated by
    `playerId`, and ordered newest first.
19. Verify competition details renders no more than three group rows and shows
    `Show more` only when applicable.
20. Verify group details highlights the authenticated player by `playerId` and
    labels that participant `You`.
21. Verify location capture is offered only for the authenticated participant
    when coordinates are missing.
22. Verify the location PUT uses `competitionActivityId`, contains no
    `playerId`, and updates local state from the response.
23. Verify permission denial and location/API failures do not remove the loaded
    group-workout list.
24. Verify iOS requests When-in-Use only and Android requests foreground
    location only.
25. Verify approximate/reduced-accuracy results remain usable and include the
    provider accuracy value.
26. Verify permanently denied and disabled-service states expose an intentional
    Settings action without opening Settings automatically.
27. Verify a one-shot capture stops after receiving a position and times out
    cleanly.
28. Verify coordinates and request bodies are absent from Flutter logs,
    analytics, and Crashlytics reporting.

Prefer repository/controller unit tests plus focused widget tests for loading,
empty, error, card rendering, pagination trigger, and rank display. Use fakes or
an injectable HTTP boundary; tests must not call Azure.

## Verification Commands

Run from the Flutter application directory:

```powershell
fvm flutter pub get
fvm flutter analyze
fvm flutter test
```

On macOS, validate the iOS metadata, pods, and unsigned release build before
testing the signed archive:

```bash
plutil -lint ios/Runner/Info.plist
fvm flutter pub get
cd ios
pod install
cd ..
fvm flutter build ios --release --no-codesign
security find-identity -v -p codesigning
```

Then build/upload through the existing signed iOS workflow or create the signed
IPA using the configured Apple Distribution identity and
`CampFitness_AppStore_Profile`. Confirm the archive contains
`NSLocationWhenInUseUsageDescription` and does not contain an Always-location
usage key or background-location mode.

On Windows, validate the Android merged release manifest and AAB:

```powershell
Push-Location android
.\gradlew.bat app:processReleaseMainManifest
Pop-Location

fvm flutter build appbundle --release
```

Inspect the generated merged manifest and verify it includes
`ACCESS_COARSE_LOCATION` and `ACCESS_FINE_LOCATION`, but not
`ACCESS_BACKGROUND_LOCATION` or a location foreground service. Use the existing
release keystore/CI secrets for the final signed AAB.

If the repository is intentionally using the globally installed Flutter SDK
instead of FVM, run the equivalent `flutter` commands and state that choice.

## Acceptance Criteria

- Flutter calls only the public BFF.
- All member leaderboard calls use `/api/v2/CompetitionReport/...`.
- Player rank comes from the API and is not recalculated by the client.
- Top 100 and around-player range are implemented without downloading the full
  leaderboard.
- Team membership and player highlighting work for competition and week views.
- Existing winner and team-detail flows continue to work with v2 responses.
- Friends Feed loads only when opened, requests 30 items, and paginates with the
  opaque cursor until `hasMore` is false.
- Feed order matches the server response and is not changed by `updatedAt`.
- All three feed card types render from structured data and tolerate optional
  AI text.
- Loading, empty, retry, refresh, and pagination states are usable on mobile.
- Competition details shows up to three recent group workouts, with a complete
  grouped-list subpage and participant detail view.
- Group participants are deduplicated and the authenticated player is
  highlighted using `playerId`.
- Location is captured only after explicit consent and updated through the
  owner-only BFF route using `competitionActivityId`.
- iOS includes the When-in-Use purpose string and CocoaPods permission macro;
  Android remains foreground-only without background-location permissions.
- App Store and Google Play privacy disclosures are updated before release, and
  existing signing identities are preserved unless an asset is actually
  expired, lost, or compromised.
- Existing app functionality remains intact.
- `flutter analyze` and all tests pass.

Before editing, summarize the current files and flows you will change. After
implementation, report exact files changed, endpoints adopted, test results,
and any remaining manual QA steps for Android and iOS.
