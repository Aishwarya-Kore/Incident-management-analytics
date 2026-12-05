# Incident-management-analytics

This project analyzes IT incident management data to understand incident volume, SLA performance, resolution time, priority, categories, assignment-group workload, and incident handling patterns.

## 🎯 Business Objective

The objective of this project is to help an IT operations team monitor incident performance and identify areas that may require operational attention.

The analysis focuses on:

- Incident volume over time
- Priority-wise incident distribution
- SLA performance, including SLA misses by priority
- Resolution time
- Incident categories
- Assignment-group workload
- Reopened incidents
- Reassignment patterns

## 🗂️ Dataset & Data Grain

The dataset is a public ServiceNow-based incident event log. It contains **141,712 event-level records** representing incident state changes for **24,918 unique incidents**, opened between **29 Feb 2016 and 16 Feb 2017**.

An incident appears multiple times because its lifecycle contains multiple events, such as:

**New → Assigned → In Progress → Resolved → Closed**

### Why incident-level analysis matters

Priority, category, assignment group, SLA flag and reassignment count can change between events. Counting distinct incidents grouped by these fields at event level counts the same incident in several groups. For example, incidents counted by priority added up to 25,333 instead of 24,918.

To fix this, all KPIs use an **incident-level table (one row per incident)**:

- Priority, category, assignment group and SLA status come from the incident's **final event** (highest `sys_mod_count`)
- Reassignment and reopen counts use the **maximum** across the incident's events
- Resolution time = resolved time minus opened time, for incidents with a resolved timestamp
- The dataset uses `?` for missing values, which are treated as `Unknown` (category) or `Unassigned` (assignment group)

## 🛠️ Tools & Technologies

| Tool            | Purpose                                            |
| --------------- | -------------------------------------------------- |
| Python / Pandas | Data cleaning, validation and exploratory analysis |
| PostgreSQL      | Data storage and SQL analysis                      |
| SQL             | Incident-level view, KPI calculation and analysis  |
| Excel           | PivotTable-based analysis                          |
| Power BI        | Interactive dashboard and visualization            |

## 🐍 Python Analysis

Script: [`incident_python_corrected.py`](./incident_python_corrected.py)

Python and Pandas were used for:

- Dataset inspection and data quality checks
- Converting `?` placeholders to missing values
- Data-type conversion and date parsing (checked that only missing values became null)
- Resolution and closure time calculation
- Building the **incident-level table** (final-event attributes plus lifecycle maximums)
- Reconciling the result against the SQL view
- Exploratory analysis by priority, category, SLA status and reassignment

## 🗄️ SQL Analysis

Script: [`incident_level_corrected.sql`](./incident_level_corrected.sql)

- An `incident_level` view built with `DISTINCT ON` (latest event per incident) and a CTE (lifecycle measures)
- Validation: one row per incident, category totals reconcile to 24,918, date range, data quality counts
- Incident volume by priority
- SLA compliance, and SLA missed rate by priority
- Resolution time by priority: average, median and 90th percentile
- Category concentration with share and cumulative share (window functions)
- Assignment-group workload
- Reassignment bands and reopened incidents
- Monthly incident volume

## 📊 Excel Analysis

Excel was used for PivotTable-based analysis including:

- Incident volume by priority
- SLA performance
- Monthly incident volume
- Incident volume by category
- Assignment-group workload
- Average resolution time by priority
- Reopened incidents
- Priority vs. category analysis

## 📈 Power BI Dashboard

The Power BI dashboard is built on the incident-level table and provides an interactive view of incident management performance.

### Key KPIs

- Total Incidents
- SLA Compliance %
- SLA Missed Incidents
- Average and Median Resolution Hours
- Reopened Incidents

### Dashboard Analysis

The dashboard allows analysis of incidents by:

- Priority
- SLA status
- Category
- Assignment group
- Time period
- Reassignment band

## 💡 Business Value

This analysis provides a structured view of IT incident operations and can help teams investigate:

- Changes in incident volume
- SLA performance and where SLAs are missed
- Resolution-time patterns
- High-volume incident categories
- Assignment-group workload
- Reopened incidents
- Reassignment patterns

The analysis can support further investigation into operational bottlenecks and service-management performance.

## Key findings

- **63.42% SLA compliance**: 9,115 of 24,918 incidents missed SLA.
- **Critical and High incidents almost always miss SLA**: 98.1% (265 of 270) and 99.5% (406 of 408), compared with 35.5% for Moderate and 15.9% for Low.
- **Critical incidents take the longest to resolve by median** (80.2 hours vs 21.6 for Moderate), so priority is not translating into faster resolution.
- **Median resolution is 22.1 hours vs a 178.2-hour average** (23,362 resolved incidents): a small number of very long tickets skews the average.
- **275 incidents (1.1%) were reopened.**
- **One assignment group (Group 70) handles 37.9% of incidents** (9,444); 2,157 incidents (8.7%) ended with no group recorded.
- **Four categories account for 48.2% of incidents** (Categories 42, 26, 53 and 46); the top ten account for 75.9%.

## Definitions

| Term | Definition |
| ---- | ---------- |
| Incident-level attributes | Taken from each incident's final event |
| SLA missed | Final event has `made_sla = false` (this agrees with "any event missed" for all 24,918 incidents) |
| Resolution hours | `resolved_at` minus `opened_at`, for incidents with a resolved timestamp |
| Reopened | Maximum `reopen_count` across the incident's events is above 0 |
| Reassignment band | Based on the maximum reassignment count: 0, 1-2, 3-5, 6+ |


## 👩‍💻 Skills Demonstrated

**Data Analysis:** Python, Pandas, SQL, Excel, Power BI

**Database:** PostgreSQL

**Analytics:** Data Cleaning, Data Validation, Data Grain, KPI Development, Exploratory Data Analysis, Aggregation, Time-Period Analysis

**Power BI:** DAX, KPI Cards, Filters, Slicers, Charts, Interactive Dashboard

**SQL:** GROUP BY, CASE, CTEs, DISTINCT ON, DISTINCT COUNT, Aggregate Functions, Window Functions, Percentiles
