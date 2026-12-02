# Codex prompt: CampFit competition owner console

Implement an owner-only competition-management experience across:

- Core API: `services/campfit-core-api`
- Mobile BFF: `services/campfit-bff-mobile`
- Flutter: `C:\ssaad\FitnessTrackerSolution\client\CampFitnessChallengeMobileApp`

Inspect existing entities, controllers, services, payment flows, authorization,
Flutter navigation, and Firebase Storage patterns before changing code. Reuse
existing conventions and do not change unrelated competition, scoring, payment,
or authentication behavior.

## Goal

Allow a subscribed player who created a competition to configure payments,
weeks, goals, teams, team members, week-level game rules, and champion bonuses
from an owner-only hamburger menu in competition details.

The server is authoritative. Flutter may hide owner actions for non-owners, but
every write API must independently verify identity and ownership.

## Required authorization

For every owner mutation:

1. Resolve the Firebase bearer token to the caller's Player record.
2. Require the caller to be the competition creator/owner.
3. Reject another user's competition ID with `403`.
4. Never trust a body `playerId`, `createdBy`, or `isOwner` field.
5. Require `Player.IsSubscribed == true` for competition creation.
6. Return `401` for missing/invalid authentication, `403` for authenticated
   non-owners, `404` for unknown resources, and `400` for invalid input.

Use a single reusable Core authorization service/policy rather than duplicating
ownership checks in every controller.

## Owner UI

In Flutter competition details, show an owner hamburger/menu only when the
existing competition DTO says `isOwner == true`. Do not use this client value
as authorization.

Menu sections:

- Competition settings: edit private code, banner image, payment windows.
- Weeks: add a week and edit that week's group/team-game rules.
- Teams: add/edit team, upload avatar, assign players, dissolve team.
- Current week: award champion bonus.

The synthetic `All` week cannot be edited. Week-scoped actions require a real
selected week.

## API contracts

Expose public mobile routes through the BFF. Analytics remains private. Use the
existing BFF Firebase bearer-token forwarding style. Contract names below are
recommended stable routes; match existing route conventions where an endpoint
already exists.

### 1. Create competition

`POST /api/competitions`

Request:

```json
{
  "name": "Spring Steps Challenge",
  "description": "Team competition",
  "startDate": "2026-04-01T00:00:00Z",
  "endDate": "2026-05-01T00:00:00Z",
  "privateCode": "SPRING-2026",
  "backgroundUrl": "https://firebasestorage.googleapis.com/.../banner.jpg"
}
```

Response `201`:

```json
{
  "id": "competition-uuid",
  "name": "Spring Steps Challenge",
  "privateCode": "SPRING-2026",
  "backgroundUrl": "https://firebasestorage.googleapis.com/.../banner.jpg",
  "isOwner": true,
  "defaultTrashTeam": {
    "id": "team-uuid",
    "name": "CampFit",
    "isTrash": true
  }
}
```

Core must set creator/owner from authenticated identity, create the default
`CampFit` trash team in the same transaction, and reject unsubscribed callers.

Flutter image flow: use the existing `image_picker` and Firebase Storage
patterns, upload first, obtain the download URL, then call this endpoint. Use a
competition-scoped storage path. Do not store image bytes in Core.

### 2. Payment price windows

The owner supplies Stripe **price IDs**. A Stripe Product ID is optional
metadata only; Checkout must charge using `priceId`.

`GET /api/competitions/{competitionId}/payment-options`

Response `200`:

```json
{
  "items": [
    {
      "id": "competition-payment-uuid",
      "priceId": "price_123",
      "productCode": "spring-early-bird",
      "displayName": "Early bird",
      "startsAt": "2026-03-01T00:00:00Z",
      "endsAt": "2026-03-15T23:59:59Z",
      "isActive": true
    }
  ]
}
```

`POST /api/competitions/{competitionId}/payment-options`

Request:

```json
{
  "priceId": "price_123",
  "productCode": "spring-early-bird",
  "displayName": "Early bird",
  "startsAt": "2026-03-01T00:00:00Z",
  "endsAt": null
}
```

Response `201`: one payment-option object as above.

`PUT /api/competitions/{competitionId}/payment-options/{paymentOptionId}`

Request: same body. Response `200`: updated payment option.

`DELETE /api/competitions/{competitionId}/payment-options/{paymentOptionId}`

Use soft deactivation if the record has player payments; do not invalidate
historical checkout records.

Rules:

- Start is required; end is optional.
- End must be after start when provided.
- Define and test deterministic selection of the active price. Recommended:
  reject overlapping active windows for the same competition.
- Player checkout resolves the active window server-side; the client never
  chooses a `priceId`.
- A verified and idempotent Stripe completion creates/reactivates
  `CompetitionPlayerPayment` and follows existing competition enrollment rules.

### 3. Goals and competition weeks

`GET /api/competition-goals?active=true`

Response `200`:

```json
{
  "items": [
    {
      "id": "goal-uuid",
      "name": "Zone 3 endurance",
      "minDurationInMinutes": 20,
      "maxDurationInMinutes": 60,
      "heartRateZone": 3,
      "allowedWorkoutCountPerDay": 1,
      "minWorkoutDaysPerWeek": 3,
      "maxWorkoutDaysPerWeek": 5
    }
  ]
}
```

`POST /api/competitions/{competitionId}/weeks`

Request:

```json
{
  "name": "Week 1",
  "startDate": "2026-04-01T00:00:00Z",
  "endDate": "2026-04-07T23:59:59Z",
  "competitionGoalId": "goal-uuid"
}
```

Response `201`:

```json
{
  "id": "week-uuid",
  "competitionId": "competition-uuid",
  "name": "Week 1",
  "competitionGoalId": "goal-uuid",
  "isActive": false
}
```

Validate an active goal, valid date range, and no overlapping competition weeks.

### 4. Teams and avatars

`GET /api/competitions/{competitionId}/teams`

Response `200`:

```json
{
  "items": [
    {
      "id": "team-uuid",
      "competitionId": "competition-uuid",
      "name": "Trail Blazers",
      "avatarUrl": "https://firebasestorage.googleapis.com/.../team.png",
      "isTrash": false,
      "playerCount": 8
    }
  ]
}
```

`POST /api/competitions/{competitionId}/teams`

Request:

```json
{
  "name": "Trail Blazers",
  "avatarUrl": "https://firebasestorage.googleapis.com/.../team.png"
}
```

Response `201`: team object. New normal teams must default to `isTrash: false`.

`PUT /api/competitions/{competitionId}/teams/{teamId}`

Request: name and/or avatar URL. Response `200`: updated team.

Use the existing Firebase Storage upload approach for avatar URLs. Extend team
leaderboard response models and Flutter cards to display `teamAvatarUrl` with a
safe placeholder.

### 5. Assign players to a team

`GET /api/competitions/{competitionId}/players`

Response `200`:

```json
{
  "items": [
    {
      "playerId": "player-uuid",
      "displayName": "Taylor Runner",
      "avatarUrl": "https://...",
      "teamId": "team-uuid-or-null",
      "status": "ACTIVE"
    }
  ]
}
```

`PUT /api/competitions/{competitionId}/teams/{teamId}/players`

Request:

```json
{ "playerIds": ["player-uuid-1", "player-uuid-2"] }
```

Response `200`:

```json
{ "teamId": "team-uuid", "assignedPlayerIds": ["player-uuid-1", "player-uuid-2"] }
```

Adapt the existing `CompetitionRegisteredPlayer` bulk team-assignment endpoint
behind this owner-safe contract, rather than duplicating assignment logic.

### 6. Dissolve team

`POST /api/competitions/{competitionId}/teams/{sourceTeamId}/dissolve`

Request:

```json
{ "targetTeamId": "team-uuid" }
```

Response `200`:

```json
{
  "sourceTeamId": "source-team-uuid",
  "targetTeamId": "team-uuid",
  "reassignedPlayerCount": 6,
  "teamDeactivated": true
}
```

Execute atomically: validate both teams belong to the competition, reject the
trash team as source or target where inappropriate, reassign active players,
then soft-deactivate the source team. Decide before coding whether scored teams
can be dissolved and how historical leaderboard attribution is preserved.

### 7. Week group-exercise and team-games settings

`GET /api/competitions/{competitionId}/weeks/{weekId}/group-exercise-settings`

Response `200` or `404` if not configured:

```json
{
  "id": "settings-uuid",
  "competitionWeekId": "week-uuid",
  "allowCrossTeamGroup": true,
  "allowTeamGames": false,
  "minAllowedMembersPerTeam": 2,
  "maxAllowedMembersPerTeam": 5,
  "timegapInMinutes": 15,
  "bonusFactor": 10
}
```

`PUT /api/competitions/{competitionId}/weeks/{weekId}/group-exercise-settings`

Request: same editable fields as response, excluding IDs.

Response `200`: saved settings.

This is an upsert over `CompetitionWeekGroupExerciseBonusPerTeam`: edit the
one existing record, create one when missing, and reject duplicate records for
repair rather than choosing an arbitrary one. Do not silently recalculate
historical scores; clarify whether changes apply only to future submissions.

### 8. Champion bonus and badge

`POST /api/competitions/{competitionId}/teams/{teamId}/champion-bonus`

Request:

```json
{
  "bonusPoints": 10,
  "badgeIconUrl": "https://firebasestorage.googleapis.com/.../champion.png"
}
```

The active week is resolved on the server. Do not accept a week ID for this
current-week command.

Response `200`:

```json
{
  "competitionId": "competition-uuid",
  "competitionWeekId": "week-uuid",
  "teamId": "team-uuid",
  "championBonusAdded": 10,
  "teamBonusTotal": 24,
  "championBadgeAwarded": true,
  "badgeIconUrl": "https://firebasestorage.googleapis.com/.../champion.png"
}
```

Use the existing team-bonus table. Add to the current value rather than
overwriting attack/defeat contributions. Make repeated request handling
idempotent through a separate award identity or an explicit replace/adjust
operation. Award the Champion badge in the same transaction and invalidate or
rebuild leaderboard state.

## Flutter requirements

1. Add owner-only screens/sheets for every API above using existing GetX,
   repositories, API service, snackbar, loading, and image-upload patterns.
2. Never block unrelated navigation while loading owner data.
3. Confirm destructive actions with player count and target team name.
4. Validate dates and required fields locally, then show server validation
   messages without losing entered form values.
5. Refresh competition details, weeks, teams, and leaderboard after success.
6. Render team avatars and champion badges on team leaderboard cards.

## BFF requirements

1. Add mobile endpoints for the owner API contracts above.
2. Validate Firebase authentication and propagate the bearer token to Core.
3. Do not proxy Stripe secrets to Flutter.
4. Preserve Core problem details/status responses where existing BFF convention
   does so.
5. Add all requests and detailed success/error examples to
   `CampFitnessChallenge.insomnia.json`; add only executable requests to the
   stripped import collection.

## Tests and acceptance criteria

Add focused tests for:

- non-owner and unsubscribed access denial;
- competition creation creates exactly one CampFit trash team;
- owner creation uses server-derived creator identity;
- payment date validation, open-ended price windows, overlap behavior, and
  idempotent payment completion;
- week goal validation and non-overlapping dates;
- team creation/avatar update and bulk assignment;
- atomic team dissolution and trash-team protection;
- group-exercise upsert and duplicate-record refusal;
- champion bonus addition without replacing existing attack/defeat values;
- champion badge award and team-avatar leaderboard output;
- Flutter owner-menu visibility, empty/error/loading states, and API refreshes.

## Decisions required before implementation

Do not guess these rules; ask for confirmation if they remain unresolved:

1. Reject payment-window overlaps, or establish precedence?
2. Is `productCode` only a human label, or must Stripe Product ID also be
   stored alongside `priceId`?
3. Can an owner change team assignments, dissolve a team, or edit week rules
   after scoring begins? If yes, should historical scores be recalculated?
4. Should a dissolved team be soft-deactivated permanently or hard-deleted?
5. Can the default CampFit trash team receive players, bonuses, or appear on
   leaderboards?
6. Is a champion bonus a one-time award per team/week, or can the owner add
   more than one adjustment?
