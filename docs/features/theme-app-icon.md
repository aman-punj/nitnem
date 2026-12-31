# Theme App Icon (Android)

On Android, the launcher icon changes to match the chosen app colour theme:

- `auto` and `dark` -> default icon (`@mipmap/ic_launcher`)
- `light` -> `@mipmap/ic_launcher_light`
- `green` -> `@mipmap/ic_launcher_green`
- `purple` -> `@mipmap/ic_launcher_purple`

iOS is unchanged and does nothing.

## How it works

1. `ThemeController` calls `AppIconService.sync(theme)` on startup and whenever the theme changes.
2. On Android, `AppIconService` sends the icon name (`default`, `light`, `green`, or `purple`) over the `com.banisagar.app/app_icon` method channel.
3. `HomeActivity` forwards it to `AppIcon.request`, which only saves the preference and does not change the launcher entry immediately.
4. When `HomeActivity.onStop` runs (not a configuration change and no audio playing), `AppIcon.apply` enables the wanted `<activity-alias>` first and then disables the others with `DONT_KILL_APP`.

## Why there is a LauncherActivity

About 10 seconds after an alias is disabled, Android closes any task that was started through it, even while the user is sharing or reading. So the aliases open `LauncherActivity`, an invisible screen that starts `HomeActivity` in its own task and passes on the intent (notification taps use the same path). The app's task is then never tied to an icon.

## Never rename or remove the activity aliases

`AndroidManifest.xml` declares four `<activity-alias>` entries pointing at `.LauncherActivity`:

- `.MainActivity` (default, enabled by default)
- `.IconLight`
- `.IconGreen`
- `.IconPurple`

Existing users' home-screen shortcuts point at `com.banisagar.app.MainActivity`, and users on alternate themes have shortcuts pointing at the corresponding alias. Renaming or removing any of these aliases will cause users to lose their app icon after updating.

## Known limit

Some Android launchers move or drop the home-screen shortcut when the active launcher icon alias changes.

A notification shown before a switch still points at the old icon, so tapping it afterwards may do nothing.
