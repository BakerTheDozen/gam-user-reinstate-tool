# Google Workspace User Reactivation Tool (GAM & AutoHotkey)

An AutoHotkey (AHK) v2 script that interfaces with Google Apps Manager (GAM) to analyze deleted Google Workspace user accounts, calculate their final purge dates, and restore/move them to a designated Organizational Unit (OU) via a clean graphical user interface.

This script simplifies the process of user reinstatement by automating CLI queries, clipboard cleaning, date calculations, and OU browsing.

---

## Features

- **Clipboard Lowercasing (`Ctrl + Shift + L`)**: Converts any text on your clipboard to lowercase immediately for easier user ID input.
- **Purge Calculation (`Ctrl + Shift + F`)**: 
  - Retrieves deletion details for a given User ID from Google Workspace.
  - Calculates the exact **20-day Google purge deadline** (the point at which a deleted account becomes unrecoverable).
  - Displays results in a neat, custom GUI showing deletion time and the final purge date.
- **Interactive Reactivation & Move**:
  - Restores/undeletes the user with a single click.
  - Prompts you for the destination Organizational Unit (OU).
- **OU Tree Browser**:
  - Dynamically fetches your organization's OU hierarchy from Google Workspace and presents it in a TreeView GUI for selection.
- **Fully Generic & Configurable**: No hardcoded domains or settings. Easily adjust the script for any organization.

---

## Requirements

To run this tool, your system must meet the following prerequisites:

1. **Operating System**: Windows 10 / 11.
2. **AutoHotkey v2.0+**: Ensure you have the modern v2 release of [AutoHotkey](https://www.autohotkey.com/) installed.
3. **GAM CLI (Google Apps Manager)**:
   - GAM or GAM-ADV3XT must be installed and configured on your machine.
   - The `gam` executable must be in your system's `PATH` environment variable so it can be run from any command line session (i.e. running `gam info domain` in cmd should succeed).
4. **Google Workspace Admin Permissions**:
   - The GAM service account/admin credentials must have permissions to:
     - View deleted users (`gam print users deleted_only`)
     - Print OUs (`gam print orgs`)
     - Undelete users (`gam undelete user`)
     - Move users to a new OU (`gam update user ... ou`)

---

## Installation & Setup

1. Clone or download this repository to your local machine.
2. Open `reinstate-account.ahk` in a text editor of your choice (e.g. VS Code, Notepad++).
3. Locate the **Configuration Section** at the top of the file:
   ```autohotkey
   ; =============================================================================
   ; CONFIGURATION SECTION
   ; =============================================================================
   ; Define your organization's default domain name (with or without the leading '@')
   global TargetDomain := "@example.com"

   ; Default Google Workspace Org Unit path to move/restore users to
   global DefaultOU := "/Enterprise Users"
   ; =============================================================================
   ```
4. Change `@example.com` to your organization's Google Workspace domain (e.g., `@mycompany.com`).
5. Update `/Enterprise Users` to your preferred default destination OU.
6. Save and close the file.

---

## How to Use

1. Double-click `reinstate-account.ahk` to run it. It will run in the background (visible as a green "H" icon in your Windows system tray).
2. **Step 1: Lowercase Clipboard (Optional)**
   - Highlight the user ID (username or email) of the account you want to look up, copy it (`Ctrl + C`), and press **`Ctrl + Shift + L`** to convert it to lowercase.
3. **Step 2: Lookup and Deletion Analysis**
   - Press **`Ctrl + Shift + F`**.
   - If you had text copied, it will pre-populate in the input prompt. Adjust the username/email if needed and click **OK**.
   - The script runs a query against GAM and analyzes deleted users matching the ID.
4. **Step 3: Analyze Purge Date**
   - A window will pop up showing:
     - The matching user email and original OU path.
     - The date and time the user was deleted.
     - The calculated **Purge Date** (exactly 20 days after deletion).
5. **Step 4: Restore and Move**
   - Click **Reactivate Account** in the results window.
   - A second window will open with the normalized target email and destination OU path.
   - Click **Select OU...** to open a dynamic tree view of all Organizational Units in your Google Workspace. Choose one and click **Use Selected**.
   - Click **MOVE / REACTIVATE**. The script will run `gam undelete` and move the user to the selected OU.
   - A confirmation dialog will appear once complete.

---

## License

This project is licensed under the [MIT License](LICENSE) - see the LICENSE file for details.
