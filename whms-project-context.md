# Wi-Fi Heat Map System (WHMS) - Project Context

## Overview
WHMS is a dual-platform system designed to capture, cache, and visualize Wi-Fi telemetry (RSSI and BSSID). It uses a strict offline-first architecture to ensure no data is lost during network dead zones.

## Tech Stack (Locked In)
*   **Mobile Client:** Flutter / Dart
*   **Web Dashboard:** React.js (Vite)
*   **Backend & Auth:** Firebase (Cloud Firestore & Firebase Authentication)
*   **Local Caching (Mobile):** SQLite 
*   **Mapping UI:** Leaflet.js (Web) / flutter_map (Mobile)
*   **Hardware Interface:** Android WifiManager API (Android 8+)

## Core Architecture Rules
1.  **Offline-First:** All telemetry data MUST be written to the local SQLite database first. The background sync service will handle pushing batches to Firebase only when internet connectivity is verified.
2.  **Privacy:** Scanning is strictly user-initiated. Do not implement continuous background scanning.
3.  **UI/UX:** Focus on functional architecture over styling right now. 

## Current Agent Goal (Week 8 Sprint)
Generate the foundational backend connections and data layer. 
*   [If in Mobile Repo]: Focus on Firebase initialization, the SQLite helper class, the network sync service, and the native Android WifiManager channel.
*   [If in Web Repo]: Focus on Firebase initialization, the React-Leaflet base map rendering (using a static custom floor plan image), and a Firestore hook to ingest spatial data.