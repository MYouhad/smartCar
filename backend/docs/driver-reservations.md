# Contrat entre les trajets Driver et les réservations

Le client Driver utilise les routes authentifiées de DEV 3 disponibles dans
`5613fc0`.

- `GET /api/v1/reservations/driver/requests?status=PENDING` liste les demandes du conducteur.
- `PATCH /api/v1/reservations/:id/accept` confirme la demande et répond avec le statut `CONFIRMED`.
- `PATCH /api/v1/reservations/:id/reject` refuse la demande et répond avec le statut `REJECTED`.
- Les deux décisions envoient un objet JSON vide. Les gestes Swipe et les boutons passent par la même méthode.

Sur `main`, la route de liste s'appelle encore `driver/incoming` et le
repository de réservations est vide. Les routes de DEV 3 ont été essayées sur
MariaDB dans une copie isolée. Leur intégration reste nécessaire pour activer
les demandes dans l'application principale.

## Conventions à aligner avant l'intégration

Le champ `trips.seats` représente la capacité totale offerte dans les API
Trajets. Les places restantes se calculent en retranchant les places des
réservations `CONFIRMED` de cette capacité. La version DEV 3 testée
décrémente également `trips.seats` à l'acceptation. Avec une capacité de
trois et une place confirmée, combiner les deux méthodes affiche une place
restante au lieu de deux.

Les opérations doivent verrouiller la ligne du trajet avant celles des
réservations afin de partager le même ordre de verrouillage entre
acceptation, modification et annulation. Une modification de trajet refuse
une capacité inférieure aux places confirmées. Une annulation par le
conducteur met à jour le trajet et ses réservations `PENDING` et
`CONFIRMED` dans la même transaction. Les décisions et notifications
administratives suivent leurs propres parcours.

Les routes privées Trajets exposent `details.availableSeats` et
`confirmedPassengerNames` au conducteur propriétaire. Aucune donnée de
passager n'est ajoutée à la recherche publique.
