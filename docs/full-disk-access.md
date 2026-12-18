# Allow Full Disk Access

Disbar needs Full Disk Access to change two of macOS's own settings files: Control Center's menu bar list and the Accessibility settings that hide the Live Activity. It uses the access for nothing else, and nothing leaves your Mac.

These steps are for macOS 27.3 and later. Disbar shows the same steps in its setup window. **Show me how** opens them one at a time, with these screenshots, in a small window that stays above System Settings.

1. **Click Open Settings… in Disbar, then click Full Disk Access** in Privacy & Security.

   <picture>
     <source media="(prefers-color-scheme: dark)" srcset="../Assets/full-disk-access/step1-dark.png">
     <img src="../Assets/full-disk-access/step1-light.png" alt="Full Disk Access in Privacy & Security" width="470">
   </picture>

2. **Click + below the list, choose Disbar, then click Add.** Disbar is in your Applications folder.

   <picture>
     <source media="(prefers-color-scheme: dark)" srcset="../Assets/full-disk-access/step2-dark.png">
     <img src="../Assets/full-disk-access/step2-light.png" alt="The + button, then Disbar and Add in the file picker" width="470">
   </picture>

3. **Click Bypass System Protections.** The sheet is titled *Choose Folders for "Disbar" to Access Instead of Full Disk Access*. Disbar needs Full Disk Access, so use this button rather than **Choose Folders**.

   <picture>
     <source media="(prefers-color-scheme: dark)" srcset="../Assets/full-disk-access/step3-dark.png">
     <img src="../Assets/full-disk-access/step3-light.png" alt="The Bypass System Protections button" width="540">
   </picture>

4. **Click OK next to each item, then click Turn On Full Disk Access.** The sheet, titled *Your Mac will not be able to protect your data from "Disbar"*, lists everything Full Disk Access covers: reading and changing all your data, hidden and recently deleted photos, and website history. **Turn On Full Disk Access** becomes available once every item says OK.

   <picture>
     <source media="(prefers-color-scheme: dark)" srcset="../Assets/full-disk-access/step4-dark.png">
     <img src="../Assets/full-disk-access/step4-light.png" alt="An OK button and Turn On Full Disk Access" width="540">
   </picture>

5. **Enter your password and click Modify Settings.**

   <picture>
     <source media="(prefers-color-scheme: dark)" srcset="../Assets/full-disk-access/step5-dark.png">
     <img src="../Assets/full-disk-access/step5-light.png" alt="The password prompt with Modify Settings" width="255">
   </picture>

Disbar notices within a few seconds, shows **Allowed**, and comes back to the front. If macOS quits Disbar to apply the change, Disbar opens again on the same step.

## If Disbar still says it's waiting

- **Disbar is listed but still waiting:** select Disbar in the Full Disk Access list, click **−**, then add it again with steps 2 to 5.
- **You chose Choose Folders by mistake:** remove Disbar from **Privacy & Security › Files & Folders**, then add it to Full Disk Access with steps 2 to 5.
- **Still stuck:** [report an issue](https://github.com/stuible/disbar/issues/new) with your macOS version and where Disbar is installed.
