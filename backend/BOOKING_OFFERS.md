# Passenger ride offers

Deploy the API and Flutter client together. New POST /reservations requests require a positive whole-MAD `offered_price` per seat. Older clients that omit the field receive HTTP 400. The existing startup migration runner applies `20261211000002-booking-offers.js` to MySQL. Run it in staging first and back up bookings before deployment. The migration adds nullable columns and preserves existing bookings.

## Booking behavior

A verified passenger selects a published trip through search. They can include up to five other departures with identical origin and destination within one hour. Each selected departure gets a pending booking with the same request group. The driver sends one per-seat quote. Passenger confirmation checks the quoted amount, owner, trip status, departure time and remaining seats in a transaction. It closes competing pending bookings in the group. A pending cancellation closes the group. The older driver accept action quotes the passenger amount for negotiated bookings and retains the previous behavior for older bookings without a passenger price.

## Location and notifications

- Passengers can drop two optional pins on the map. Address text alone does not provide coordinates.
- The driver can share pickup GPS from trip details and explicitly report arrival per passenger. Pickup GPS is shared with all confirmed passengers on the trip. Foreground updates run every eight seconds until stopped, paused or disposed. A previous fix may remain visible for up to 60 seconds.
- The passenger page refreshes booking data every six seconds. During the trip it also listens to the existing location socket. Notifications use the existing push service after transaction commit.
- Set `SMARTCAR_OSRM_URL` on the API to the base URL of an approved OSRM driving router. The router receives driver and stop coordinates. Without this setting, or when routing fails, only straight-line distances are available. The app uses OpenFreeMap for map tiles.
- Reports are stored in `bookings.passenger_report`. There is no automatic support dispatch. The driver profile uses initials because verification photos are private. No passenger-visible driver phone field is available.

## Device verification

Use separate verified passenger and driver accounts in staging. Publish two trips for the same route. Check the per-seat and total amounts for two seats, quote both, then accept one. Verify that only the chosen booking consumes seats. Test cancellation, stale offers and simultaneous attempts to claim the last seat. Check that an unrelated user cannot read the trip position. Verify pickup sharing, arrival, chat, notifications, driver start and completion, then submit one cash-trip review and reopen history.
