# CIIT HEAT MAP
**SOFTWARE ENGINEERING 2**

**Presented by:**
Zach Alexandre C. Nogueras
Lloyd Hanz L. Lorenzo
Sean Audric R. Salvador
Danielle Sophia S. Serrato
Noah Francine Adrianna Mireille C. Peñaranda
Mikhail G. Gregorio

**Presented to:**
Ms. Mendoza
October 10, 2026

---

## Table of Contents
1. INTRODUCTION
   1.1 Purpose
   1.2 Scope
   1.3 Definitions, Acronyms, and Abbreviations
   1.4 References
2. OVERALL DESCRIPTION
   2.1 Product Perspective
   2.2 Product Functions
   2.3 User Classes and Characteristics
   2.4 Operating Environment
   2.5 Assumptions and Dependencies
3. SPECIFIC REQUIREMENTS
   3.1 Functional Requirements
      3.1.1 Automated Telemetry Collection
      3.1.2 Manual Community Reporting
      3.1.3 Offline-First Data Caching & Synchronization
      3.1.4 Heat Map Visualization Dashboard
   3.2 Non-Functional Requirements
      3.2.1 Performance Requirements
      3.2.2 Efficiency and Battery Optimization
      3.2.3 Security Requirements
   3.3 External Interface Requirements
      3.3.1 User Interfaces
      3.3.2 Hardware Interfaces
      3.3.3 Software Interfaces
4. SYSTEM DIAGRAMS
   4.1 Use Case Diagram
   4.2 Class Diagram (UML)
   4.3 Activity Diagram (Offline-First Telemetry Sync)
   4.4 Sequence Diagram (Manual Report Submission)
   4.5 Diagram Flowchart
5. ACCEPTANCE CRITERIA
   5.1 General Acceptance Criteria
6. USER STORIES
   6.1 User Stories and Referenced General Acceptance Criteria
7. PRODUCT BACKLOG
   7.1 Product Backlogs

---

## 1. INTRODUCTION

### 1.1 Purpose
The purpose of this document is to define the software requirements for the development of a Wi-Fi Heat Map System (WHMS). The system will visualize Wi-Fi signal strength and coverage across a specific area or building. The system will build the dataset by combining automated network telemetry and user-submitted reports. It will help users identify areas with strong, moderate, and weak Wi-Fi signals and assist administrators in analyzing network coverage and identifying possible connectivity problems.

### 1.2 Scope
The Wi-Fi Heat Map System will support:
*   Devices that use Android 8+
*   Wi-Fi signal strength monitoring
*   Uploading and managing floor plans or maps
*   Generation of Wi-Fi heat maps
*   Visualization of strong and weak signal areas
*   Recording of Wi-Fi access point information
*   Viewing signal strength measurements
*   Identification of Wi-Fi dead zones
*   Reporting and analysis of Wi-Fi coverage
*   User and administrator management
*   Automated background telemetry collection from user devices
*   Manual user reports for signal quality
*   Offline-first data caching and synchronization
*   Tracking of specific router hardware via BSSID

### 1.3 Definitions, Acronyms, and Abbreviations
*   **Wi-Fi:** Wireless networking technology used to connect devices to the internet or a local network.
*   **Heat Map:** A visual representation that uses different colors to show the strength or quality of Wi-Fi signals across an area.
*   **Administrator:** A user with permission to manage maps, access points, measurements, and system settings.
*   **User:** A registered user who can view Wi-Fi heat maps and perform permitted measurements.
*   **Access Point:** A device that provides wireless network connectivity.
*   **WHMS:** Wifi Heat Map System.
*   **BSSID:** Basic Service Set Identifier, the unique physical MAC address of an individual Access Point.
*   **RSSI:** Received Signal Strength Indicator, which measures the power level of a radio signal received by a wireless device such as a smartphone, router, or laptop. Typically expressed in decibels relative to a milliwatt (dBm).
*   **Dead Zone:** An area where Wi-Fi connectivity is unavailable or consistently poor
*   **Telemetry:** Automatically collected device or network measurement data
*   **Offline-First:** An approach that allows supported functions to operate without an active internet connection

### 1.4 References
*   Chia, Z. Y., Goh, P. Y., Ong, L. Y., & Tan, S. C. (2025). The Challenge of Dynamic Environments in Regard to RSSI-Based Indoor Wi-Fi Positioning-A Systematic Review. Future Internet, 17(12), 540. https://doi.org/10.3390/fi17120540
*   Received Signal Strength - an overview. ScienceDirect Topics. (n.d.). https://www.sciencedirect.com/topics/computer-science/received-signal-strength
*   What is a Wi-Fi Heat Map?. SolarWinds. (n.d.). https://www.solarwinds.com/resources/it-glossary/wi-fi-heat-map
*   Wi-Fi Heat Maps. ekahau by Accenture. (n.d.). https://www.ekahau.com/solutions/wi-fi-heatmaps/
*   Wifi Manager. Android Developers. (n.d.). https://developer.android.com/reference/android/net/wifi/WifiManager

---

## 2. OVERALL DESCRIPTION

### 2.1 Product Perspective
The Wi-Fi Heat Map System (WHMS) is a standalone web-based and mobile system designed to capture, process, and map spatial Wi-Fi telemetry. It bridges client-side data collection with central administrative mapping services to provide accurate indoor/outdoor signal visualization.

### 2.2 Product Functions
*   **Floor Plan & Map Management:** Allows administrators to upload, scale, calibrate, and manage building floor plans or geographic map layers.
*   **Wi-Fi Telemetry & Measurement Collection:**
    *   **Automated Telemetry:** Automatically captures RSSI and BSSID from active user devices.
    *   **Manual User Reporting:** Enables users to submit signal quality reports and feedback for specific locations.
*   **Heat Map Generation:** Computes spatial signal density (dBm thresholds) and overlays color-coded heat map gradient layers onto floor plans.
*   **Access Point & BSSID Tracking:** Logs and catalogs individual router hardware via BSSIDs, mapping AP locations and associated signal metrics.
*   **Dead Zone & Coverage Analytics:** Identifies coverage gaps, generates coverage summaries, and highlights weak signal zones for administrative troubleshooting.
*   **Offline-First Synchronization:** Caches measurement data locally on user devices during network loss and syncs automatically once connectivity is restored.
*   **User & Role Administration:** Manages account registration, role-based access control (Admin vs. Standard User), and privacy preferences.

### 2.3 User Classes and Characteristics
*   **Administrator:** Uploads floor plans, manages APs/BSSIDs, analyzes heat maps, identifies dead zones, and configures system settings.
*   **Standard User:** Views heat maps, contributes background signal data, submits manual signal reports, and tracks local signal strength.

### 2.4 Operating Environment
*   **Client Operating Environment:** Android 8.0+ (for telemetry collection) and modern web browsers (Chrome, Edge, Safari, Firefox) on any OS.
*   **Network & Hardware Constraints:** Devices must have functional Wi-Fi hardware capable of reading RSSI and BSSID data. Requires HTTP/HTTPS protocols for client-server data synchronization

### 2.5 Assumptions and Dependencies
*   Users grant required location and Wi-Fi scanning permissions on mobile devices.
*   Floor plans uploaded by administrators are accurately scaled and formatted.
*   Device OS API support for background Wi-Fi scanning and RSSI acquisition.

---

## 3. SPECIFIC REQUIREMENTS

### 3.1 Functional Requirements

#### 3.1.1 Automated Telemetry Collection
*   **Description:** Upon the user's confirmation, the mobile application scans the environment for Wi-Fi network data.
*   **Input:** User interaction (start/stop button), device OS network permissions, and physical environment.
*   **Process:** Upon user activation, the system will begin temporarily scanning the environment to extract the RSSI and BSSID of the nearby access points connected to the user's device. The scan automatically terminates after a set duration (e.g., 30 seconds) or when manually stopped by the user.
*   **Output:** The formatted telemetry data containing the timestamp, RSSI, and BSSID, which is then synced to the backend.
*   **Acceptance Criteria:** The app successfully initiates a scan upon user activation, logs the required data, and stops the scanning process when the session duration expires or when stopped by the user.

#### 3.1.2 Manual Community Reporting
*   **Description:** The system must allow users to manually log signal quality and their location if background telemetry is unavailable or as supplementary data.
*   **Input:** User-selected location (e.g., "Room 501") and a subjective network quality rating (e.g., strong, weak, disconnected).
*   **Process:** The system pairs the user's manual input with the exact timestamp and pushes the report to the database.
*   **Output:** The report is compiled into the campus heat map app's data.
*   **Acceptance Criteria:** A user can successfully submit a manual report, and the administrator dashboard and the visualized heat map update to reflect the new data point.

#### 3.1.3 Offline-First Data Caching & Synchronization
*   **Description:** The mobile application must cache telemetry and manual reports locally when the device loses internet connection (e.g., in a Wi-Fi dead zone) and sync them once connectivity is restored.
*   **Input:** Local SQLite/Hive database records and network connection status.
*   **Process:** The system detects an active internet connection, batches locally stored records, and securely transmits them to the backend database.
*   **Output:** Synchronized cloud database and cleared local cache.
*   **Acceptance Criteria:** Data collected during network dead zones is successfully uploaded to the server without data loss once the device can reconnect.

#### 3.1.4 Heat Map Visualization Dashboard
*   **Description:** The web dashboard must compile all collected data (telemetry and manual reports) and visually overlay it onto a campus floor plan.
*   **Input:** The compiled timestamps, BSSID, and RSSI data from the backend database.
*   **Process:** The system will calculate the average signal strength for specific zones/rooms and render the color-coded indicators (e.g., green for strong connections and red for weak) over the floor plan.
*   **Output:** A visual heat map for administrators and users.
*   **Acceptance Criteria:** The dashboard must accurately reflect real-time and historical network health across different uploaded floor plans.

### 3.2 Non-Functional Requirements

#### 3.2.1 Performance Requirements
*   The backend architecture must be capable of processing batched telemetry payloads from up to 500 concurrent mobile client users without dropping data.
*   The web dashboard must render the heat map overlay within 3 seconds of the user selecting a floor plan.

#### 3.2.2 Efficiency and Battery Optimization
*   The mobile application must restrict network scanning strictly to user-initiated sessions. The application must not execute continuous Wi-Fi usage when closed or minimized in order to preserve battery life.

#### 3.2.3 Security Requirements
*   All telemetry data transmitted between the mobile application and the backend database must be encrypted in transit using standard HTTPS/TLS protocols.
*   Access to the Web Dashboard's floor plan management and system settings must be restricted through role-based access control (RBAC) to verified Administrators only.

### 3.3 External Interface Requirements

#### 3.3.1 User Interfaces
The Wi-Fi Heat Map System shall provide a simple, user-friendly interface that allows users and administrators to access the system's features efficiently. The system shall include the following interfaces grouped by platform:

**Web Dashboard Interfaces:**
*   **Login Page:** Allows registered users and administrators to log in securely.
*   **Dashboard:** Displays available floor plans, recent measurements, and Wi-Fi coverage summaries.
*   **Floor Plan Management Page:** Allows authorized administrators to upload, view, update, and manage building floor plans.
*   **Access Point Management Page:** Allows authorized users to record and manage Wi-Fi access point information.
*   **Signal Measurement Page:** Allows users to record Wi-Fi signal-strength measurements and associate them with locations on a floor plan.
*   **Heat Map Viewer:** Displays color-coded Wi-Fi signal strength, measurement points, and a legend identifying strong, moderate, weak, and very weak signal areas.
*   **Reports Page:** Allows authorized users to view and export Wi-Fi coverage reports.
*   **Administration Page:** Allows administrators to manage user accounts, permissions, and system settings.

**Mobile Application Interfaces:**
*   **Telemetry Session Page:** Allows the user to start or stop the automated Wi-Fi data collection. Displays real-time metrics like time elapsed and network SSID during the current session.
*   **Manual Reporting Page:** Allows users to submit their subjective feedback on the network's performance. Features an input form with a location selector (a dropdown menu for the specific campus, floor, and room), signal quality ratings (strong, weak, and dead zone), and an open-ended text box for further information.
*   **Sync Status Screen:** Displays the state of the offline cache system of the app. Shows if there are currently any locally stored telemetry data or manual reports that still await upload to the database. It also shows the progress of any ongoing synchronization and upload processes during internet connectivity.
*   **Mobile Heat Map Viewer:** Displays color-coded Wi-Fi signal strength, measurement points, and a legend identifying strong, moderate, weak, and very weak signal areas.

#### 3.3.2 Hardware Interfaces
The system may interact with the following hardware components:
*   **Wi-Fi-Enabled Devices:** Computers, laptops, tablets, or smartphones used to access the application and collect signal-strength measurements.
*   **Wireless Network Adapter:** A compatible Wi-Fi adapter used to obtain signal-strength readings, where supported by the device and operating system.
*   **Storage Devices:** Local or network storage used to store floor-plan images, generated reports, and other system files.

#### 3.3.3 Software Interfaces
The system shall interact with the following software components, depending on the final implementation:
*   **Mobile Client Framework (Flutter):** Used for developing the mobile application and to manage the session state for the telemetry collection. It is also an efficient interface for native Android OS permissions and APIs.
*   **Local Caching Database (SQLite):** A lightweight database that can be integrated directly into the mobile client to securely store and cache telemetry data and user reports during dead zones.
*   **Backend & Database System (Firebase):** Cloud Firestore will be used as the database to ingest, store, and synchronize unstructured telemetry data from concurrent mobile clients. Firebase Authentication will manage user and administrator credentials.
*   **Web Dashboard Framework (React.js):** Used for developing a responsive web dashboard for administrators of the network. It will be used to seamlessly display the collected Wi-Fi data and user reports in real time as they get uploaded to the database.
*   **Mapping & Visualization Library (Leaflet.js & flutter_map):** Leaflet.js is an open-source JavaScript library used to render the campus floor plan images and to overlay the heat map. flutter_map is the equivalent for the mobile interfaces.
*   **Device OS API (Android WifiManager):** This API will allow the app to access low-level network states, extract the BSSID from the access points, and gather the raw RSSI.

---

## 4. SYSTEM DIAGRAMS

### 4.1 Use Case Diagram
**Description:** A use case diagram shows the interactions between users (actors) and the system. In the WHMS, the primary actors are Standard Users (Students/Staff) and Administrators.
*   **Actors:** Standard User, Administrator
*   **Use Cases:**
    *   *Standard User:* Start/stop telemetry session, submit manual signal report, view mobile heat map, check offline sync status.
    *   *Administrator:* Upload/manage floor plans, manage access points (BSSID), view web heat map dashboard, export coverage reports, manage user access.
*   **Diagram:** The use case diagram should depict the above interactions with arrows showing which actors perform which use cases.

### 4.2 Class Diagram (UML)
**Description:** The class diagram shows the structure of the system, including its classes, attributes, methods, and the relationships between them.
*   **Classes:**
    *   *User:* Attributes: userID, email, role. Methods: login(), logout().
    *   *Telemetry Record:* Attributes: recordID, rssi, bssid, timestamp, location. Methods: saveLocally(), syncToCloud().
    *   *FloorPlan:* Attributes: planID, building Name, imageURL, scale. Methods: upload(), update().
    *   *Access Point:* Attributes: macAddress_BSSID, location, status. Methods: register(), updateStatus().
*   **Diagram:** The class diagram should show relationships such as:
    *   User "generates" TelemetryRecord.
    *   Administrator "manages" FloorPlan and Access Point.
    *   TelemetryRecord "maps to" FloorPlan and "identifies" Access Point.

### 4.3 Activity Diagram (Offline-First Telemetry Sync)
**Description:** The activity diagram shows the workflow of data collection and the offline-first caching mechanism.
*   **Steps:**
    1.  User initiates a telemetry scanning session.
    2.  The system extracts Wi-Fi data (RSSI, BSSID, timestamp).
    3.  The system writes the telemetry data directly to the local SQLite database.
    4.  The background sync service checks the current internet connection status.
    5.  Decision Node: Is the device connected to the internet?
        *   If Yes: The sync service batches the un-synced SQLite records and transmits them to the Firebase database.
        *   If No: The sync service goes idle, retaining the records safely in the SQLite database until the next connection check.
    6.  The system ends the scan.
*   **Diagram:** The flow should emphasize that the primary data flow goes straight from extraction to the local database. The connectivity decision node happens after the local save, splitting into a cloud upload path or an idle path.

### 4.4 Sequence Diagram (Manual Report Submission)
**Description:** A sequence diagram shows the interaction between system components over time when a user submits a manual network report.
*   **Components:** Mobile Client (Flutter), Local Database (SQLite), Backend Database (Firebase Firestore), Web Dashboard (React)
*   **Sequence:**
    1.  User inputs location and signal quality rating into the Mobile Client.
    2.  Mobile Client attaches a timestamp and writes the payload to the Local Database (SQLite).
    3.  Local Database returns a success confirmation to the Mobile Client.
    4.  Mobile Client displays a "Report Saved" notification to the User.
    5.  The sync service detects the new local record and verifies internet connectivity.
    6.  The sync service sends a POST request with the report payload to the Backend Database (Firebase).
    7.  Firebase authenticates the request, stores the data point, and marks the local record as synced.
    8.  Firebase pushes a real-time state update to the Web Dashboard to recalculate the heat map overlay.
*   **Diagram:** The diagram should show vertical lifelines for the User, Mobile Client, Local DB, Firebase, and Web Dashboard in chronological order.

### 4.5 Diagram Flowchart
*(See visual flowchart in final PDF version)*

---

## 5. ACCEPTANCE CRITERIA

### 5.1 General Acceptance Criteria
The Wi-Fi Heat Map System (WHMS) shall be considered acceptable when the following conditions are met:
1.  **User Authentication:** The system shall allow registered users and administrators to log in securely and restrict access to features according to their assigned roles and permissions.
2.  **Floor Plan Management:** The system shall allow authorized administrators to upload, view, update, and manage floor plans or maps of supported buildings and areas.
3.  **Wi-Fi Signal Measurement:** The system shall collect Wi-Fi signal strength measurements from compatible devices and allow users to submit manual reports of signal quality.
4.  **Access Point Identification:** The system shall record available access point information, including the BSSID when accessible, to distinguish individual physical access points.
5.  **Heat Map Generation:** The system shall generate a color-coded Wi-Fi heat map based on available signal measurements and display areas with strong, moderate, weak, and very weak Wi-Fi signals.
6.  **Measurement Visualization:** The system shall display recorded signal measurements and their associated locations on the corresponding floor plan.
7.  **Dead Zone Identification:** The system shall identify and visually indicate areas with consistently weak or unavailable Wi-Fi signals based on the available measurement data.
8.  **Reporting and Analysis:** The system shall allow authorized users to view Wi-Fi coverage summaries and generate or export reports containing relevant signal measurements and coverage information.
9.  **Data Management:** The system shall store collected measurements, user-submitted reports, floor plans, and access point information so that authorized users can retrieve them when needed.
10. **Offline Data Handling:** When offline functionality is supported, the system shall cache eligible measurements locally and synchronize stored data with the central system when connectivity is restored.
11. **User and Administrator Management:** The system shall allow administrators to manage user accounts, permissions, and applicable system settings.
12. **Interface Usability:** The system shall provide accessible navigation between its main pages and display measurement results, heat maps, and relevant error messages in a clear and understandable manner.
13. **Data Accuracy and Consistency:** The system shall display signal measurements using the appropriate units, including RSSI in dBm when available, and shall associate measurements with the correct floor plan, location, and access point whenever the required information is available.
14. **System Reliability:** The system shall handle unavailable Wi-Fi readings, invalid user input, unsupported files, and synchronization failures without causing the application to crash or corrupt previously stored data.
15. **Verification and Testing:** The system shall pass functional tests for its core features, including authentication, floor plan management, signal measurement, heat map generation, data storage, and reporting before it is approved for deployment.

---

## 6. USER STORIES

### 6.1 User Stories and Referenced General Acceptance Criteria

| User Story ID | Reference PBID | User Story | Acceptance Criteria |
| :--- | :--- | :--- | :--- |
| US01 | PB01 | As a user, I want to log in securely so that I can access the Wi-Fi mapping system. | Given valid credentials, when I log in, then I am redirected to the appropriate dashboard. |
| US02 | PB02 | As an administrator, I want role-based access control so that only authorized administrators can access administrative features. | Given a regular user account, when I access an admin-only feature, then access is denied. |
| US03 | PB03 | As an administrator, I want to upload and manage building floor plans so that Wi-Fi measurements can be mapped to specific locations. | Given a valid floor plan file, when I upload it, then the system stores and displays the floor plan. |
| US04 | PB04 | As a user, I want to measure Wi-Fi signal strength and identify the access point so that I can assess connection quality in my current location. | Given a supported device, when I perform a measurement, then the system records the available RSSI and BSSID information. |
| US05 | PB05 | As a user, I want to submit a Wi-Fi quality report for a specific location so that other users can understand connection quality in that area. | Given a location and report details, when I submit the report, then the system saves it with the corresponding location. |
| US06 | PB06 | As a user, I want the system to generate a color-coded Wi-Fi heat map so that I can understand signal coverage across an area. | Given sufficient signal measurements, when the heat map is generated, then the system displays the defined signal-strength categories. |
| US07 | PB07 | As a user, I want to view Wi-Fi measurements and generated heat maps over a building floor plan so that I can identify signal quality in specific areas. | Given an available floor plan and measurements, when I open the viewer, then the measurements and heat map appear at their corresponding locations. |
| US08 | PB08 | As a user, I want to identify Wi-Fi dead zones so that I can locate areas with weak or unavailable connections. | Given sufficient measurement data, when the system analyzes coverage, then it highlights areas that meet the defined dead-zone criteria. |
| US09 | PB09 | As an administrator, I want to manage Wi-Fi access point information so that the system can distinguish between different access points. | Given access point details, when I add or update an access point, then the system saves its information and BSSID. |
| US10 | PB10 | As a user, I want my Wi-Fi measurements and reports to be saved locally when I am offline so that I do not lose collected data. | Given no internet connection, when I record a measurement or report, then the system stores it locally for later synchronization. |
| US11 | PB11 | As a user, I want locally cached measurements and reports to synchronize automatically when connectivity returns so that my data becomes available in the system. | Given pending local data and a restored connection, when synchronization runs, then the system uploads the data without creating duplicate submissions. |
| US12 | PB12 | As an authorized user, I want to view and export Wi-Fi coverage reports so that I can review and share coverage findings. | Given available coverage data, when I request a report, then the system generates a summary that I can export in a supported format. |
| US13 | PB13 | As a user, I want to view historical Wi-Fi measurements and their timestamps so that I can compare signal quality over time. | Given previously saved measurements, when I open measurement history, then the system displays the recorded values and timestamps. |
| US14 | PB07 | As a mobile user, I want to view Wi-Fi signal coverage through the mobile application so that I can check signal quality while moving around a building. | Given available coverage data, when I open the mobile heat map viewer, then I can view coverage information on my device. |
| US15 | PB14 | As a tester, I want to test the system's core features so that I can verify that the Wi-Fi mapping system works as expected. | Given the system's implemented features, when I run the defined tests, then the results indicate whether each feature meets its requirements. |

---

## 7. PRODUCT BACKLOG

### 7.1 Product Backlogs

| ID | Product Backlog Item | Description | Priority |
| :--- | :--- | :--- | :--- |
| PB01 | User Authentication | Allow users and administrators to log in securely using Firebase Authentication. | High |
| PB02 | Role-Based Access Control | Restrict administrative features to authorized administrators. | High |
| PB03 | Floor Plan Management | Allow administrators to upload, view, update, and manage building floor plans. | High |
| PB04 | Wi-Fi Signal Measurement | Collect Wi-Fi signal strength (RSSI) and available access point identifiers (BSSID). | High |
| PB05 | Manual Community Reporting | Allow users to submit Wi-Fi quality reports for specific locations. | High |
| PB06 | Heat Map Generation | Generate color-coded maps showing strong, moderate, weak, and very weak Wi-Fi signals. | High |
| PB07 | Heat Map Viewer and Measurement Visualization | Display generated heat maps and signal measurements over the corresponding floor plans. | High |
| PB08 | Dead Zone Identification | Identify areas with consistently weak or unavailable Wi-Fi signals. | High |
| PB09 | Access Point Management | Record and manage Wi-Fi access point information and BSSIDs. | Medium |
| PB10 | Offline Data Caching | Store signal measurements and reports locally when internet connectivity is unavailable. | High |
| PB11 | Data Synchronization | Automatically upload cached measurements and reports when connectivity returns. | High |
| PB12 | Wi-Fi Coverage Reports | Allow authorized users to view and export Wi-Fi coverage summaries. | Medium |
| PB13 | Measurement History | Store and retrieve previous signal measurements and timestamps. | Medium |
| PB14 | System Testing | Test authentication, measurements, floor plan management, heat map generation, storage, and reporting. | High |