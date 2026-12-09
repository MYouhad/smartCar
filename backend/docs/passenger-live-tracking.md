# Passenger live trip tracking

## Active bookings

`GET /api/v1/live-trips/active-bookings` requires a Firebase bearer token. The server resolves the SmartCar user from the verified token and returns only that user's confirmed bookings whose associated trip is currently `in_progress`.

Successful response:

```json
{
  "trips": [
    {
      "bookingId": "booking-uuid",
      "tripId": "trip-uuid",
      "origin": "Campus",
      "destination": "City centre",
      "departureAt": "2026-12-08T08:00:00.000Z",
      "status": "in_progress"
    }
  ]
}
```

An empty result is `{ "trips": [] }`. A missing SmartCar profile returns 404. The route accepts no passenger identifier; ownership always comes from the verified Firebase token. It intentionally omits driver profile information and coordinates because the current Trip model does not store route coordinates.

## Live location

The passenger selects a returned trip and connects to the authenticated Socket.IO server. The client requests `trip:location:join` with that trip ID. The server checks again that the caller is the trip's driver or has a confirmed booking on an in-progress trip. It acknowledges with the latest fresh location, if one exists, and streams subsequent `driver:location` events to the authorized trip room. The Flutter tracking screen leaves that room and disposes its socket when closed; the existing Socket.IO reconnect path rejoins and requests the latest location.
