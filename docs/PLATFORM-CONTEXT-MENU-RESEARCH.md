# Cross-platform Context Menu Feasibility

Research snapshot: 2026-12-11. This note compares supported extension points for custom file actions. It does not claim that every desktop environment or macOS version behaves identically; each platform backend needs its own compatibility and integration tests.

## Summary

A Linux or macOS companion is feasible, but neither platform exposes the same system-wide registry model that this Windows module manages. Linux context menus belong to individual file managers and desktop environments. macOS offers Finder extensions and action workflows that run through Apple's extension and service systems. A shared command-definition format could sit above these mechanisms, but the menu installation and runtime integration must remain platform-specific.

## Linux

| File manager / mechanism | What it provides | Main limitation for this project |
| --- | --- | --- |
| GNOME Files (Nautilus) scripts | Executable scripts in `~/.local/share/nautilus/scripts` appear in a Scripts submenu. The selected files are passed as script parameters. | Limited placement and menu modeling; Nautilus-specific. Background and multi-selection behavior need separate handling. |
| Nautilus extensions | `Nautilus.MenuProvider` has hooks for selected files and the current folder background and can build menu items and submenus. | A native plugin interface, with compatibility depending on Nautilus API and extension runtime versions. It is not a desktop-wide registration API. |
| KDE Dolphin service menus | `.desktop` service entries describe actions, MIME filters, commands, and file URL placeholders; service menus can group actions. | Specific to KDE's KIO/Dolphin service-menu format and placeholder conventions. |
| Xfce Thunar custom actions | User actions can be filtered by file/folder context and invoke commands with Thunar-specific substitutions. | Stored and interpreted by Thunar; does not automatically add actions to other file managers. |

The GNOME documentation explicitly describes both script-based context actions and the Nautilus menu-provider extension API. KDE documents Dolphin service menus as `.desktop` service entries with MIME filtering and command placeholders. The common element is the action (label, command, and selection), not how it is registered or rendered.

## macOS

### Finder Sync extensions

Apple's Finder Sync extension API can supply contextual menus for selected items, a folder background, and sidebar items. It can inspect the selected URLs while constructing the menu. The extension must be part of a host app and is scoped to folders it monitors; it is not a generic way to add a verb everywhere in Finder. This is the closest native match for a direct, target-aware Finder menu backend.

### Quick Actions and Services

macOS action extensions and Automator workflows can appear as Finder Quick Actions or Services. These are useful for file-processing actions and can run on selected input, but the system controls where and when they appear. They do not provide the same free-form nested-menu layout and placement control as the Windows registry API or Finder Sync menu callback.

## What could be shared

The existing folder-and-script idea can be a portable authoring format if its metadata describes intent rather than raw registry values. A shared definition could include:

- display name, command/script, icon, and groups;
- applicable object kinds (selected files, directories, disks, or background/container);
- selection mode (single selection, one invocation with a batch, or one invocation per item);
- file-type or property conditions where the backend supports them;
- platform capability requirements and unsupported-feature behavior.

Each backend would translate that definition into native registrations and invocation arguments. The public API should expose backend capabilities rather than pretending that every platform supports identical targets, placement, conditions, icons, or group nesting.

## Suggested project shape

1. Keep `PSWindowsContextMenuManager` as the Windows registry backend.
2. Prototype Linux support for one file manager first, probably Dolphin service menus for a compact declarative backend or Nautilus scripts/extensions for GNOME coverage. Add Thunar as a distinct backend only when there is a concrete user base.
3. Treat macOS as a separate host-app/extension project. Start with Finder Sync for direct contextual menus, then assess Quick Actions as a simpler route for file-oriented actions.
4. Define a shared manifest only after one backend is implemented on each desired platform. This will reveal which fields are portable and which need capability checks.

PowerShell Core can remain the command authoring/runtime choice when installed, but Linux and macOS still need their own native menu registration or extension host. A PowerShell module by itself cannot install a Nautilus, Dolphin, Thunar, or Finder extension using the Windows registry implementation.

## References

- GNOME Files user documentation, scripts in the context menu: [File manager behavior preferences](https://help.gnome.org/gnome-help/nautilus-behavior.html)
- Nautilus extension interface: [Nautilus.MenuProvider](https://gnome.pages.gitlab.gnome.org/nautilus/iface.MenuProvider.html)
- KDE developer documentation: [Creating Dolphin service menus](https://develop.kde.org/docs/apps/dolphin/service-menus/)
- Apple Finder Sync extension guide: [App Extension Programming Guide: Finder Sync](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/Finder.html)
- Apple Finder Sync menu callback: [FIFinderSyncProtocol.menu(for:)](https://developer.apple.com/documentation/findersync/fifindersyncprotocol/menu%28for%3A%29)
- Apple actions and Quick Actions: [Activity views and action extensions](https://developer.apple.com/design/human-interface-guidelines/activity-views)
- Apple systemwide Services: [Making a Systemwide Service](https://developer.apple.com/library/archive/documentation/LanguagesUtilities/Conceptual/MacAutomationScriptingGuide/MakeaSystem-WideService.html)
- Xfce custom actions overview: [Thunar documentation](https://docs.xfce.org/xfce/thunar/custom-actions)
