# Rider app matching changes

- Added available shipment pool using `GET /api/rider/open-shipments`.
- Added atomic self-assignment using `POST /api/rider/shipments/:id/accept`.
- Added Available Deliveries section to dashboard.
- Added Available Deliveries section to the Deliveries/Offers screen.
- Kept existing dispatch assignment offers and accept/reject workflow.
- Added Premier vs paid shipment indicators.
- Removed parcel weight from rider offer cards because weight is no longer part of the pricing flow.
- Refreshes both available shipments and dispatch offers together.
- No new Flutter packages are required.
