## What changed since the older walk

Faults found on next-build b789dc565 that this walk no longer finds (the test's readings, not checked by eye):

- Company, Manage, Customers: Back now returns to Manage.
- Bank, Tax: Back now returns to the Bank.
- Insurance, a company: Back now returns to the list.

Still landing on the phone's home screen, and probably intended because these are tabs inside an app, not pages: Invest tab, Luxury showroom tab, Inbox filters. "Choose a city" still ignores the edge swipe.

The Map was not walked: its controls were redesigned and the test cannot find the old list button.
