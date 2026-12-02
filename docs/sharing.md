# Giving Vroo to your riding group

Vroo isn't in any app store yet, so you give it to your group yourself. This page covers how, phone by phone, and what to do at the meeting point.

## What every rider needs

- A phone: Android 10 or later, or an iPhone on iOS 17 or later.
- Their intercom or earphones, paired with the phone as usual.
- To talk over mobile data, the group's relay server (see below). To talk without signal, a box on the bike ([hardware.md](hardware.md)).

## Android phones

1. **Build the app on your Mac:** `cd app && flutter build apk --release`. The file is `app/build/app/outputs/flutter-apk/app-release.apk`.
2. **Send the file to the riders,** for example in your group chat.
3. **Each rider taps the file to install it.** The phone asks whether to allow installing apps from that chat app: allow it, then install.
4. **On some Android phones,** each rider also opens Settings → Apps → Vroo → Battery, picks **Unrestricted** (or turns on **Allow background activity**), and checks Vroo isn't on a list of sleeping or restricted apps. Otherwise the phone may stop the ride when the screen is off.

**Updates:** build again and send the new file. It installs over the old one and keeps the rider's group, as long as you build it on the same Mac. If a rider uninstalls Vroo, they join the group again from its QR code.

**One thing to watch:** Google is bringing in developer checks for apps installed outside its store, starting in 2026–27. They may mean registering as a developer before riders can install the file. Installing from your Mac over a USB cable keeps working either way.

## iPhones

- **With a free Apple account:** plug each iPhone into your Mac and install from there ([development.md](development.md)). The app stops opening after 7 days, and has to be installed again.
- **With a paid Apple Developer account** ($99 a year): an install lasts a year, and TestFlight lets riders install from a link, with no cable.

## The relay server

- **Rides over mobile data need a relay server** that every rider's phone points at. One small server serves the whole group; setting one up is the next step for the group (Plan E, Task 8).
- **Only one rider needs to type it in,** before anyone joins. Its address travels in the group's QR code, and every rider who joins from that QR code gets it.
- **If the relay server changes later,** or is typed in after riders have joined, it doesn't reach them by itself. Type it in on one phone, and everyone does **Join group** again from that phone's QR code.

## At the meeting point

1. **One rider starts the group:** **Start group** on the home screen. Best if that rider has typed in the relay server, so the QR code carries it.
2. **Everyone else joins:** **Join group**, then scan the QR code on any member's phone (**Show its QR code** on their home screen). Latecomers can scan anyone's.
   - **iPhones can't scan it live yet.** The rider showing the code takes a screenshot and sends the picture only to the riders, since anyone who has it can join the group. On the iPhone, tap **Join group**, then the photo button at the bottom of the scanner, and pick the picture.
3. **Each phone shows "Before your first ride"** until everything is set. Do what it lists.
4. **Everyone taps Start ride,** locks the phone and puts it away.

The group is saved on each phone, so next time it's just **Start ride**.
