**New in 0.2.0: less access**

- From macOS 27.3, Dyogène no longer needs Full Disk Access. It names the few protected folders that hold a lot of data (Mail, Messages, the Trash, large app containers) and helps you allow only those, in System Settings, Privacy & Security, Files & Folders.
- If Dyogène already has Full Disk Access on such a Mac, it offers to replace it by those folders. Nothing changes until you do it, and you can keep it.
- On earlier versions of macOS nothing changes: Full Disk Access stays optional.
- Fix: on macOS 27, Dyogène said Full Disk Access was off even when it was on.
