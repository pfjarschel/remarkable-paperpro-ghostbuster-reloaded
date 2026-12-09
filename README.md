# GhostBuster for reMarkable Paper Pro (Gallery 3)

**Eliminate severe color/black ghosting on early-batch reMarkable Paper Pro tablets without sacrificing writing latency.**

---

## 📖 The Problem

Early manufacturing batches of the **reMarkable Paper Pro** featured first-generation E Ink Gallery 3 (AceP 2) color panels. While these panels worked well at launch, recent firmware updates introduced aggressive partial refresh strategies to make the UI feel "snappier."

For newer hardware revisions with updated display characteristics, this works fine. But on earlier hardware, frequent partial refreshes leave behind **severe green and black ghosting artifacts** across the screen when:
* Turning pages or navigating hyperlinks in PDFs and notebooks
* Opening and closing the Settings menu
* Erasing handwritten strokes with the Marker / Marker Plus
* Navigating between views

Because many users bought their devices second-hand or live in countries where reMarkable does not offer warranty replacements, many were left with severely compromised devices.

---

## 💡 The Solution

**GhostBuster** is a lightweight, non-invasive extension built for `qt-resource-rebuilder` (via `XOVI`). It patches the high-level QML UI layer to trigger native hardware full-waveform clears (`GhostBuster_Gallery3`) at the exact moments when ghosting occurs.

* **Zero pen latency impact**: Drawing and writing speed are 100% untouched.
* **100% Non-invasive & Safe**: Lives completely in userland memory (`/home/root/xovi/`). **Never modifies read-only rootfs partitions or system binaries**.
* **Completely reversible**: Uninstalling is as simple as running `./uninstall.sh`.
* **Modular Design**: Choose only the modules you want.

---

## 🧩 Modules Overview

| Module | Status | Description |
| :--- | :--- | :--- |
| **Page Turns & Navigation** | **Recommended** (Default: Yes) | Asynchronous-aware refresh: waits until views finish rendering before clearing on page flips, fast scrolling, link jumps, and library folder navigation. |
| **Settings Menu** | **Recommended** (Default: Yes) | Debounces the refresh by 400ms when opening and closing device Settings and document settings (PDF/notebook/ebook) so views completely paint before refreshing. |
| **Stylus Eraser** | Optional (Default: No) | Triggers a full refresh ~400ms after you lift the eraser. Great if your panel exhibits heavy ghosting specifically after erasing strokes. |
| **5-Finger Gesture** | Optional (Default: No) | Enables a system-wide 5-finger screen tap gesture anywhere (Library, Documents, Settings) for an immediate manual hardware clear without interfering with single-finger touch. |

> **Why are only Page and Settings recommended by default?**  
> For most users, page navigation and settings transitions represent 99% of ghosting triggers. Keeping the eraser module optional preserves maximum snappiness during rapid note-taking, and the 5-finger gesture is rarely needed once automated clears are running.

---

## 📋 Prerequisites

1. A **reMarkable Paper Pro**. The patches are not tied to a firmware version: they keep working across updates as long as the screens they touch are still there (see [Firmware compatibility](#-firmware-compatibility)).
2. SSH access enabled on your tablet (via USB or Wi-Fi).
3. **[XOVI](https://github.com/asivery/xovi)** and **qt-resource-rebuilder** installed on the device.

---

## 🚀 Quick Start (Installation)

Connect your Paper Pro via USB (or Wi-Fi), clone this repository, and run the interactive installer:

```bash
git clone https://github.com/pfjarschel/remarkable-paperpro-ghostbuster-reloaded.git
cd remarkable-paperpro-ghostbuster-reloaded
./install.sh
```

The installer guides you through each module, deploys them, restarts the interface and then checks the tablet's log to confirm every patch applied on your firmware; any module that doesn't fit is removed automatically and reported. It requires key-based SSH access; with password-only SSH, copy the files you want from `dist/` to `/home/root/xovi/exthome/qt-resource-rebuilder/` and run `/home/root/xovi/start`. A manual install skips the automatic check; if a screen misbehaves, remove that module's file and run `/home/root/xovi/start` again.

### Automated / Non-interactive Install

To install the recommended defaults (Page + Settings) automatically without prompts:

```bash
./install.sh -y
```

*(Optional: pass device IP if connecting over Wi-Fi: `./install.sh 192.168.1.xxx`)*

---

## 🗑️ Uninstallation

To remove all GhostBuster modules and restore stock behavior:

```bash
./uninstall.sh
```

---

## 🔄 Firmware compatibility

GhostBuster doesn't ship per-firmware builds. The patches refer to screens and functions by name, and the firmware-specific part (the `hashtab` that maps those names) is generated on your tablet by XOVI. So whatever firmware XOVI supports, GhostBuster can try.

What can still change between firmware versions is the screens themselves. Each patch only inserts a line or two into reMarkable's own code instead of replacing it, so stock behavior added in newer firmware is kept. If an update moves or renames something a module relies on:

* qmldiff leaves that screen **stock** (it never applies a half-matching patch), and
* the installer detects it in the log, removes that module and tells you which one.

Most minor updates should leave these screens alone. After a major redesign, a module may drop out until its source in `src/` is updated: pull requests are very welcome, and the steps are below.

Running a newer firmware? Opening an issue with the installer's final summary (which modules applied and which were removed) helps everyone know what works.

## 🛠️ Building & Updating Patches

The human-readable source diffs are in `src/`; `dist/` holds the same diffs hashed. Avoid adding imports such as `QtQuick 2.0` that the target file doesn't already use: on newer firmware they can shadow types (e.g. `Connections.enabled`) and break the screen.

1. Copy `/home/root/xovi/exthome/qt-resource-rebuilder/hashtab` from your tablet.
2. Install [`qmldiff`](https://github.com/asivery/qmldiff).
3. Check, then hash into `dist/`:
   ```bash
   qmldiff check-compatibility hashtab src/*.qmd
   cp src/*.qmd dist/ && qmldiff hash-diffs hashtab dist/*.qmd
   ```
4. Optionally, dry-run the patches against the firmware's extracted QML to catch moved code before touching the tablet:
   ```bash
   qmldiff apply-diffs --hashtab hashtab <extracted-qml-root> /tmp/patched src/*.qmd
   ```
5. Run `bash tests/test_install.sh`, then `./install.sh`: its on-device check confirms the result.

---

## 📜 Credits & Acknowledgments

* Special thanks to **[asivery](https://github.com/asivery)** for creating `XOVI`, `qt-resource-rebuilder`, and `qmldiff`.
* The reMarkable modding community.

---

## 📄 License

GPL-3.0 License.
