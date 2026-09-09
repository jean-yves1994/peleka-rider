# Peleka Rider App — Backend Match

This rider app is matched to the updated Peleka backend.

## New rider workflow

The app now supports two sources of work:

1. **Available deliveries**
   - `GET /api/rider/open-shipments`
   - Standard customer shipments appear only after payment.
   - Premier/contract customer shipments can appear before payment.
   - Rider claims with `POST /api/rider/shipments/:id/accept`.

2. **Dispatch offers**
   - Existing assignment workflow remains available.
   - `GET /api/rider/assignments?status=offered`
   - Accept/reject behavior is unchanged.

The backend claim endpoint is atomic, so two riders cannot successfully claim the same shipment.

## Premier deliveries

Premier deliveries are labelled in the rider app as:

> PREMIER • PAYMENT DUE LATER

The rider does not collect payment from the customer. The shipment can be claimed and delivered normally; billing is handled through the customer's later payment flow.

## Pricing / weight

Weight is no longer displayed as a pricing-related value in the rider's available/dispatch cards. The backend no longer requires weight or free-km fields for price calculation.

Legacy `parcel_weight_kg` data may still exist in shipment records for compatibility.

## API base URL

The app uses:

`API_BASE_URL`

Default:

`https://peleka-server.vercel.app`

Example:

```bash
flutter run --dart-define=API_BASE_URL=https://peleka-server.vercel.app
```

## Dependencies

No new Flutter dependency was required for the rider self-assignment changes. The existing Dio, Riverpod, geolocator, image picker, maps, and secure storage dependencies remain appropriate.
