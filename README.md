# Converge Station IIoT

An end-to-end Industrial IoT pipeline on the **Converge Station** scene in Factory I/O: from the PLC on the shop floor, through an edge PC, to the cloud, with live analytics and machine-learning anomaly detection.

مشروع IIoT كامل على مشهد Converge Station في Factory I/O، من الـ PLC في أرض المصنع لحد الـ Cloud، مع تحليلات لحظية وكشف أعطال بالـ ML.

![ML anomaly on line 2](docs/screenshots/ml-anomaly-line2.jpg)

🎬 Demo video (1 min 37 s): [docs/converge-station-demo.mp4](docs/converge-station-demo.mp4)

## Architecture

```
Factory I/O (Converge Station scene)
        │  simulated I/O
Siemens S7-1500 on PLCSIM Advanced (TIA Portal V19)
        │  S7 protocol, read every 500 ms
Node-RED (edge PC)
   ├── SQL Server        history: one row per pallet, one row per state change
   ├── Edge dashboard    KPIs + descriptive, diagnostic, predictive, prescriptive
   ├── ML                Isolation Forest anomaly detection on line 2
   └── MQTT → Mosquitto (local broker, 127.0.0.1)
                 │  bridge, TLS on port 8883, outbound only
              EMQX Cloud
```

## What it does
- **Control:** an S7-1500 program runs both lines of the scene with a PackML-style state machine (Execute, Aborted, Stopped, Idle...) and fault codes.
- **Data:** Node-RED reads the PLC over S7, logs every pallet and every state change to SQL Server, and publishes them over MQTT.
- **Analytics:** OEE, availability, performance, throughput, faults and MTTR, plus the four levels of analysis: what is happening, why, what comes next, and what to do.
- **ML:** an Isolation Forest trained on 120 healthy line 2 pallets flags unusual pallets. An alarm needs 2 of the last 3 pallets to be unusual.
- **Cloud:** Mosquitto bridges the data to EMQX over TLS, and queues it while the link is down.

## Results
| Test | Result |
|---|---|
| Baseline, 10 min healthy run | Line 1: 38 pallets, 7.785 s average. Line 2: 36 pallets, 15.178 s average |
| ML on 90 unseen pallets | Caught 23 of 25 worn pallets, 6 false alarms out of 65 healthy |
| Simulated wear (settle time 500 → 3000 ms) | Transfer time 7.42 → 12.33 s; the diagnosis named the transfer as the cause |
| Cloud cut, 3 min | No message lost: SQL kept logging, EMQX caught up after reconnect |
| Emergency stop | State went to Aborted, the fault was logged and MTTR measured |

## Cybersecurity: 5 of 7 layers
| Layer | What is done |
|---|---|
| Network | Mosquitto listens on 127.0.0.1 only; the cloud link is outbound only |
| Transport | TLS on port 8883 with the EMQX certificate checked |
| Identity | One user per service; the Node-RED SQL user has SELECT and INSERT only |
| Controller | The PLC clamps the only value written from the edge (500 to 3000 ms) |
| Data | Local history, persistent broker, queue of up to 10,000 messages |
| Physical, policies | Out of scope in a simulation |

Known gaps: S7 PUT/GET has no authentication (OPC UA is the alternative in a real plant), and the EMQX ACL is not restricted to topics yet.

## Built with AI
- The PLC code was generated with AI, then reviewed and tested on PLCSIM Advanced.
- The ML model was built with AI and tested on pallets it never saw.
- An AI agent helped capture the dashboard shots and edit the demo video.

Every step was verified by me on the running station.

## Repository contents
| Folder | Contents |
|---|---|
| `plc/` | TIA Portal V19 archive (`ConvergeStation.zap19`) and the SCL source of the blocks |
| `node-red/` | Full flow export (`flows.json`), ML anomaly flow, SQL analytics flow |
| `sql/` | Database setup, analytics queries, demo queries |
| `mosquitto/` | Example config with placeholders for the EMQX bridge |
| `docs/` | Presentation, demo commands, demo video, screenshots |

## Run it
1. Open `plc/ConvergeStation.zap19` in TIA Portal V19 (Retrieve), download to PLCSIM Advanced and set it to RUN.
2. Open the Converge Station scene in Factory I/O and connect it to the PLC.
3. Run `sql/ConvergeDB_Setup.sql` in SSMS, create the login `nodered_user`, then run it again.
4. Install Node-RED with `node-red-contrib-s7`, `node-red-contrib-mssql-plus` and `@flowfuse/node-red-dashboard`, import the flows, and enter your own SQL and MQTT credentials.
5. Copy `mosquitto/mosquitto.conf.example` to `mosquitto.conf`, fill in your EMQX host and password, and restart Mosquitto.
6. Open `http://localhost:1880/dashboard/converge`.

No credentials are in this repository: `flows_cred.json` and `mosquitto.conf` are excluded on purpose.

## Tools
Siemens TIA Portal V19 · PLCSIM Advanced · Factory I/O · Node-RED · SQL Server · Mosquitto · EMQX · Isolation Forest

---
Abdulrhman S. Al-Gazar · Senior Industrial Automation Engineer · December 2026
