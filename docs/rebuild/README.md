# Rebuild groundwork

Jack's goal (2026-12-17): rebuild Penchant from the ground up in Swift (perhaps with Metal), to clear the technical and
UX debt left by weeks of features added without one plan. The new app keeps the useful features in their best and most
accessible form, not as a port. It comes to the user: the moment they open it shows what it needs from them today.
The coach becomes the main way to use the whole app, with rich UI in its messages; the ordinary UI is the free, fast
alternative. What stays: the database, the Watch connection, the useful data inputs, and the Terminal and Neon themes.

Nothing goes into the new app until the whole plan is written and Jack has made its calls. These files are inventory
and evidence for that plan, not designs.

| File | What it holds |
| --- | --- |
| `uat-against-the-vision.md` | What the 2026-12-17 user test (`docs/uat/2026-12-17/`) says about each goal |
| `keep-data-contract.md` | What a Swift client must honour to read and write existing data: rules, fields, sealing, keys, backup |
| `keep-server-contract.md` | The callables, their caps and fixtures, scheduled functions, auth and deploy order |
| `keep-watch-and-widgets.md` | The Watch connection, widgets, Live Activity, intents, method channels, Mac helpers |
| `keep-themes.md` | Terminal and Neon specified for a rebuild, with stills in `themes/` |
| `inputs-inventory.md` | Every data input, where it lives, what consumes it, and what testers did with it |
| `today-coach-reach.md` | What the coach sees, does and shows today, against every feature in `docs/product/` |
