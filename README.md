<img src="Rebind%20Active%20Directory%20Icon.png" alt="Rebind Active Directory" width="128">

# AD Scripts
![platform][platform-Jamf-shield] ![platform][platform-ad-shield] ![language][language-zshell-shield] ![ui][ui-swiftDialog-shield]

**macOS** scripts for use in **Jamf** that rebind, unbind or bind a Mac computer to Active Directory, either silently or through swiftDialog.

---

## Overview

| Script | Rebind | Unbind | Bind | Checks Domain Reachable | Verifies Bind | swiftDialog |
|--------|--------|--------|------|-------------------------|---------------|-------------|
| [Rebind to AD](Rebind%20to%20AD.zsh) | ✅ | ❌ | ❌ | ✅ | ✅ | ❌ |
| [AD Maintenance](AD%20Maintenance.zsh) | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |

---

## Table of Contents

- [What It Does](#what-it-does)
- [Where It Looks](#where-it-looks)
- [How It Works](#how-it-works)
- [Usage](#usage)
- [Notes for Developers](#notes-for-developers)

---

## What It Does

**Rebind to AD:**
- Confirms the Mac computer is bound to the expected AD domain
- Pings the domain to make sure it's reachable
- Force unbinds the Mac computer from AD
- Runs the Jamf bind policy and confirms the Mac computer is bound again

**AD Maintenance:**
- Checks whether the Mac computer is bound to AD
- Asks the user to rebind, unbind or bind depending on the current state
- Shows each step in a swiftDialog step list as it runs
- Shows a result at the end, or that nothing was changed

---

## Where It Looks

**AD binding:**
```
/usr/sbin/dsconfigad
```

**System-level paths:**
- `/usr/local/jamf/bin/jamf`
- `/sbin/ping`
- `/usr/local/bin/dialog` (AD Maintenance only)
- `/var/tmp/ad_maintenance_dialog.log` (AD Maintenance swiftDialog command file, removed on exit)

**Log files:**
```
~/Library/Logs/ORG/Rebind to AD <date>.log
~/Library/Logs/ORG/AD Maintenance <date>.log
```
Rebind to AD falls back to `/Library/Logs/ORG/` when no user is logged in.

---

## How It Works

### Rebind to AD

1. **Check root**
   - Exits if not running as root

2. **Check AD bind**
   - Reads the bound domain from `dsconfigad -show`
   - Exits if it doesn't match the expected domain

3. **Check domain connection**
   - Pings the domain once (5 second timeout)
   - Exits if the ping fails

4. **Unbind**
   - Runs `dsconfigad -leave` to force unbind without credentials
   - Exits if the unbind fails

5. **Rebind**
   - Runs `jamf policy -trigger` with the bind trigger
   - Re-reads `dsconfigad -show` and exits with an error if the Mac computer isn't bound again

### AD Maintenance

1. **Pre-flight checks**
   - Exits if not root, no user is logged in, or swiftDialog isn't installed

2. **If bound**
   - Asks to **Rebind**: checks domain connection, unbinds, runs the bind policy, verifies the bind
   - If the user says no, asks to **Unbind**: unbinds only
   - If the user says no again, shows "Nothing was changed"

3. **If not bound**
   - Asks to **Bind**: checks domain connection, runs the bind policy, verifies the bind
   - If the user says no, closes with nothing changed

4. **Result**
   - Each step shows pending, working, success or fail in the step list
   - On a failure the step is marked failed, the error is shown, and nothing else runs
   - Done is enabled once everything finishes

---

## Usage

Intended to be deployed as Jamf policies:

- Both must be run as root
- **Rebind to AD:** Self Service (Software Center) or run by a tech on demand; no user needs to be logged in
- **AD Maintenance:** Self Service (Software Center) only; requires a logged-in user and swiftDialog
- Both require a Jamf policy with a custom trigger that binds to AD (default `bind`)

**Parameters (same for both scripts):**

| Parameter | Variable | Description | Default |
|-----------|----------|-------------|---------|
| 4 | `expected_domain` | AD domain to bind to and verify against | `ad.example.com` |
| 5 | `bind_trigger` | Custom trigger for the Jamf bind policy | `bind` |

---

## Notes for Developers

- `dsconfigad -leave` only removes the local binding; the computer record in AD stays put so the bind policy can reuse it
- Admin groups aren't set here; the bind policy handles them
- Some networks block ICMP, so a failed ping doesn't always mean the domain is down
- Rebind to AD only runs if bound to `expected_domain`; AD Maintenance treats any domain as bound but verifies against `expected_domain`
- AD Maintenance's unbind-only path skips the ping since `-leave` doesn't talk to the domain
- Rebind to AD is the non-interactive version of AD Maintenance's rebind path

[platform-Jamf-shield]: https://img.shields.io/badge/platform-Jamf-blue
[platform-ad-shield]: https://img.shields.io/badge/platform-ad-blue
[language-zshell-shield]: https://img.shields.io/badge/language-zshell-green
[ui-swiftDialog-shield]: https://img.shields.io/badge/ui-swiftDialog-yellow
