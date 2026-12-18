# 24h cards (WhatsApp, photos, delivery badge) and delivery order contact details

## Intent
Make 24h place cards more useful (WhatsApp, photos, "delivery available" badge) and make delivery orders (water, gas, kerosene) carry the customer's real contact details and current location. Groceries keep the current flow.

## Goals
- 24h: owner adds a WhatsApp number (falls back to the phone), up to 3 photos, and a "has delivery" flag shown as a badge.
- Delivery (water, gas, oil): before sending, the customer gives name, first number (required), second number (optional) and taps "use my location"; the provider receives them with a route button. Details are remembered for next time.

## Non-goals / anti-goals
- No video (dropped by the user). No changes to the grocery order flow. No provider ever sees customer details except on an order sent to them.

## Approaches
Extend `m24_places.data` with `wa`, `im` (array of up to 3 image URLs), `dv` (0/1); extend `dlv_orders` via the `dlv_order` RPC with `p_name`, `p_ph`, `p_ph2`, exact `p_la/p_lo`. Chosen over separate tables because both are jsonb rows with guard triggers already. Images reuse `media()` + WebP and are limited to the media host.

## Decisions
- Photo, name, location or category edits send a place back to review; wa/dv edits do not.
- Customer phone must match `^07[0-9]{9}$`; second number optional with same rule; location required (Iraq bounds) for water/gas/oil, not for groc.
- Saved customer contact is stored on the device/profile only.

## Left to the builder
Validation messages, i18n entries, push body for the new order fields, tests, DB migration (needs the user's approval before applying).
