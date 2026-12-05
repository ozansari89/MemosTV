# MemosTV

A native tvOS app built with SwiftUI for browsing your [Memos](https://github.com/usememos/memos) notes on Apple TV. Notes are shown as cards, newest first. Tags are sorted by how often they are used, and everything is navigable with the Siri Remote.

## Features

- **My Notes:** Shows your own notes as cards, sorted by date (newest first).
- **Explore:** Shows public and protected notes written by other people. Your own notes are not included.
- **Spaces:** Shows the notes of every space you are a member of, each in its own tab.
- **Tags:** Collects every `#tag` in your notes and lists them from most used to least used. Selecting a tag shows only the notes that contain it.
- **Image previews:** Images attached to a note appear as a thumbnail on its card.
- **Full note view:** Selecting a card opens the complete note, including attached images and basic Markdown formatting (bold, italic, links). It scrolls with the Siri Remote.
- **Secure credentials:** The server address and access token are entered inside the app. The token is stored in the Keychain.

## Requirements

- Xcode 15 or later
- tvOS 17.0 or later (Apple TV)
- A running Memos server. This app was written for Memos 26.x. Older versions use different API paths and may not work.
- An **Access Token** created in your Memos account under **Settings > Access Tokens**.

## Installation

1. Clone the repository, or download and unzip the project:
   ```
   git clone https://github.com/ozansari89/memosTVOS.git
   cd memosTVOS
   ```
2. Double-click `MemosTV.xcodeproj`. Xcode opens the project.
3. In the **Signing & Capabilities** tab, select a **Team**. A free developer account with your Apple ID is enough.
4. Choose an Apple TV simulator or your connected Apple TV as the destination, then press **Run**.

## First launch

When the app starts, it asks for a server address and an access token:

- **Server address:** Enter only the base address, for example `https://memos.example.com` or `http://192.168.1.10:5230`. Do not add `/api` or `/memos` at the end.
- **Access token:** The token you created in Memos.

When you press **Save and connect**, the app tests the connection first. If it succeeds, the settings are saved and your notes are loaded.

Local network HTTP is already allowed through `NSAllowsLocalNetworking` in `Info.plist`, so a Memos server on your LAN works without changes. If you connect to a different plain-HTTP host, you may need to adjust `NSAppTransportSecurity`.

## Usage

| Area | What it does |
| --- | --- |
| Source bar (top) | Switches between My Notes, Explore and your spaces |
| Tag bar | Filters notes by tag. Select the same tag again to clear the filter |
| Card | Opens the full note |
| Refresh | Reloads notes from the server |
| Settings | Change the server address or token |

In the full note view, focus starts on the **Close** button. Swipe down to scroll through the content. The Menu button also closes the note.

## Project structure

```
MemosTV/
├── MemosTVApp.swift     App entry point, configuration and Keychain helpers
├── Models.swift         Memo, Attachment, Space and user models, tag parsing
├── MemosClient.swift    Memos REST client (/api/memos, /api/spaces, /api/auth/me)
├── NotesStore.swift     Loads notes, filters by source and tag, counts tags
├── NotesView.swift      Main screen, cards, tag and source bars, note view, image loader
├── SettingsView.swift   Server address and token entry, connection check
├── Info.plist           App settings and local network permission
└── MemosTV.xcodeproj    Xcode project
```

## Known limitations

- Notes are fetched completely, page by page. A very large Explore or space may take a moment to load on first open.
- Images embedded in the note text with Markdown syntax (`![](...)`) are not displayed yet. Only images attached to the note are shown.
- On cards, tags appear on their own line below the text.
- If the Memos API changes in a future version, the paths used by the app (`/api/memos`, `/api/spaces`, `/api/auth/me`) may need updating.

## Security note

Never commit your access token to the repository or share it publicly. If a token has been exposed, delete it in Memos and create a new one.

## Roadmap

- Display all images, including Markdown images inside note text
- Edit notes and create new notes
- Filters for archived and pinned notes
