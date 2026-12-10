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

## Correctif testé avant l'intégration

Le champ `trips.seats` conserve la capacité proposée par le conducteur.
Le calcul commun dans `trip-capacity.js` retranche uniquement les places
des réservations `CONFIRMED`. Avec trois places proposées et une
confirmation, la capacité reste à trois et la disponibilité vaut deux.
L'annulation d'une réservation confirmée libère sa place en changeant
son statut. Une modification explicite du trajet peut changer la capacité.

Le [correctif proposé pour DEV 3](dev3-fixed-trip-capacity.patch) s'applique
aux deux fichiers du service et du repository issus de `5613fc0`. Il
conserve les routes, les corps JSON, les statuts et les champs de réponse.
Il utilise le calcul partagé et cesse d'écrire dans `trips.seats` lors
des décisions de réservation. Les transactions DEV 3 lisent les réponses
en `READ COMMITTED` pour prendre en compte la dernière version du trajet.

L'ordre est véhicule, trajet, réservations quand une opération doit
verrouiller les trois. Une décision de réservation lit d'abord l'identifiant
immuable du trajet, verrouille le trajet, puis relit et verrouille la
réservation avant le contrôle d'accès et de statut. Les lectures de
justificatifs, de profils et de noms de passagers ne font pas partie
de ce verrouillage. Le trajet et ses réservations actives sont annulés
ensemble lors d'une annulation par le conducteur. Les décisions
administratives suivent leur propre parcours.

Les routes privées Trajets exposent `details.availableSeats` et
`confirmedPassengerNames` au conducteur propriétaire. Aucune donnée de
passager n'est ajoutée à la recherche publique.

## Reproduire la vérification

Dans une copie isolée contenant les routes, le contrôleur, le service,
le validateur et le repository Réservations de `5613fc0` ainsi que
les changements DEV 2, appliquer le correctif depuis la racine.

```sh
git apply --check backend/docs/dev3-fixed-trip-capacity.patch
git apply backend/docs/dev3-fixed-trip-capacity.patch
cd backend
# Fournir DRIVER_TEST_MYSQL_URL vers une instance de test MySQL ou MariaDB.
node tests/integration/driver-reservation-contract.cjs
```

Le test crée et supprime sa propre base. Il couvre les contrôles d'accès,
le contrat Demandes et Swipe, l'annulation passager, deux confirmations
concurrentes et les courses avec une modification de capacité ou une
annulation du trajet. Si une base a déjà reçu des décisions avec
l'ancienne écriture de DEV 3, vérifier l'origine des valeurs de
`trips.seats` avant la mise en service. Le correctif ne réécrit
aucun trajet existant.

Le cahier des charges SmartCar, sections 5.2 et 5.3, décrit les champs du
véhicule et du trajet conducteur. Il ne demande ni étapes intermédiaires
ni dépôt d'une carte d'identité ou d'un passeport dans le module Driver.
Les points de rencontre relèvent de la section Carte et localisation. La
vérification de l'identité universitaire relève de l'authentification.
