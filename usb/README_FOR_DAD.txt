OBSIDIAN - TV SETUP
===================

There is ONE thing to do by hand. Everything after it is automatic.


FIRST TIME ONLY
---------------

1. Plug this USB stick into the TV.

2. Open the TV's file manager / media browser and find the stick.

3. Open the file called  Obsidian.apk  and choose Install.
   If the TV says installing from unknown sources is blocked, allow it
   for the file manager, then open the APK again.

4. Open Obsidian once. It will ask for storage permission - say Allow.
   That permission is what lets it read this stick.

Done. Leave the stick plugged in.


EVERY TIME AFTER THAT
---------------------

Just plug the stick in. Obsidian notices by itself, sets itself up,
checks the TV over, and writes a report back onto the stick.

Nothing to press.


TO SEND THE REPORT BACK
-----------------------

Unplug the stick, put it in a computer, and look in:

    Android/data/com.merlin.obsidian/files/

Three files will be there:

    obsidian_device_scan.txt    what the TV looks like right now
    obsidian_changes.txt        what changed since last time
    obsidian_journal.log        one line per time the stick was plugged in

Send those back.


IF SOMETHING GOES WRONG
-----------------------

Nothing here can damage the TV. Obsidian only reads the stick and only
writes into its own folder on it. If the app misbehaves, uninstall it
from the TV's app settings and nothing is left behind.
