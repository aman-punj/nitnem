# Sikh Calendar

Shows upcoming Gurpurabs, Shaheedi days and Sangrands. Can send a reminder before main days.

## What the user sees

- Calendar screen: a month view with special days highlighted, previous/next month buttons, and that month's events listed below, in English or Punjabi.
- Menu card: the next event.
- "Gurpurab reminders" switch in Notifications settings.
- Works offline, using the last saved dates.

## Reminders

- All events are shown. Only main days send a notification.
- The notification comes on the evening before, between 17:00 and 23:00 IST.

## Where the dates come from

- Only SGPC's official Nanakshahi calendar. The current file is `shared/calendar/sgpc-558.json` (samvat 558).
- Dates are imported and published by hand in the admin panel.
- They are stored in Firestore at `app_config/calendar`.
- `validTo` is the last day, inclusive.
- A monthly check without AI compares the dates with SGPC's site. See `scripts/calendar/README.md`.

## Topics

- Released apps listen to `calendar_en` or `calendar_pa`, by language.
- Debug and profile builds listen only to `calendar_test`.

## Going live (checklist)

1. Publish the dates in the admin panel.
2. Deploy the backend with `CALENDAR_NOTIFICATIONS_ENABLED` not set to `"true"` (flag off).
3. Release the app.
4. Set `CALENDAR_NOTIFICATIONS_ENABLED` to `"true"`. The backend sends only when it is `"true"`.

## Every March

- Import SGPC's new calendar. The current one (samvat 558) ends on 14 March 2027.

## For developers

- Run the app for tests only with `flutter run --dart-define=USE_MOCK_DATA=true`.
- Do not open the app on live data while testing. It can send a real notification.
- Main code: `mobile_app/lib/controllers/calendar_controller.dart`, `mobile_app/lib/services/calendar_service.dart`, `backend/src/calendarReminder.js`.

## Release notes (draft)

No release notes file exists in this repository yet. The text below is a draft for the next version.

English:

New: Sikh Calendar. See upcoming Gurpurabs, Shaheedi days and Sangrands from SGPC's official Nanakshahi calendar. It works offline. You get a reminder on the evening before a main day. You can turn it off in settings. Kirtan: the next shabad now plays by itself. You can turn this off. Next, Previous and Shuffle are in the player. Your choices are saved.

Punjabi:

ਨਵਾਂ: ਸਿੱਖ ਕੈਲੰਡਰ। SGPC ਦੇ ਅਧਿਕਾਰਤ ਨਾਨਕਸ਼ਾਹੀ ਕੈਲੰਡਰ ਤੋਂ ਆਉਣ ਵਾਲੇ ਗੁਰਪੁਰਬ, ਸ਼ਹੀਦੀ ਦਿਹਾੜੇ ਅਤੇ ਸੰਗਰਾਂਦਾਂ ਵੇਖੋ। ਇੰਟਰਨੈੱਟ ਤੋਂ ਬਿਨਾਂ ਵੀ ਚੱਲਦਾ ਹੈ। ਮੁੱਖ ਦਿਨ ਤੋਂ ਇੱਕ ਦਿਨ ਪਹਿਲਾਂ ਸ਼ਾਮ ਨੂੰ ਸੂਚਨਾ ਮਿਲੇਗੀ। ਇਹ ਸੈਟਿੰਗਾਂ ਵਿੱਚੋਂ ਬੰਦ ਕੀਤੀ ਜਾ ਸਕਦੀ ਹੈ। ਕੀਰਤਨ: ਅਗਲਾ ਸ਼ਬਦ ਆਪਣੇ ਆਪ ਚੱਲੇਗਾ। ਇਹ ਬੰਦ ਵੀ ਕੀਤਾ ਜਾ ਸਕਦਾ ਹੈ। ਪਲੇਅਰ ਵਿੱਚ ਅਗਲਾ, ਪਿਛਲਾ ਅਤੇ ਸ਼ਫ਼ਲ ਬਟਨ ਹਨ। ਤੁਹਾਡੀਆਂ ਚੋਣਾਂ ਸੰਭਾਲੀਆਂ ਜਾਂਦੀਆਂ ਹਨ।
