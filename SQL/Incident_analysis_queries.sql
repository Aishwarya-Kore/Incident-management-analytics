SELECT 'distinct incidents' AS check_name, COUNT(DISTINCT number)::numeric AS value
FROM incident_event_log
UNION ALL
SELECT 'sum across priorities', SUM(n)
FROM (SELECT COUNT(DISTINCT number) AS n FROM incident_event_log GROUP BY priority) a
UNION ALL
SELECT 'sum across sla_status', SUM(n)
FROM (SELECT COUNT(DISTINCT number) AS n FROM incident_event_log GROUP BY sla_status) b;


/* ---------------------------------------------------------------------
   STEP 1. Incident-level view: ONE ROW PER INCIDENT
   - last_event : attributes as they stood at the final event
   - lifecycle  : totals across all events of the incident
   - '?' is the dataset's missing-value marker, so it becomes 'Unknown'
   --------------------------------------------------------------------- */
DROP VIEW IF EXISTS incident_level CASCADE;

CREATE VIEW incident_level AS
WITH last_event AS (
    SELECT DISTINCT ON (number)
        number,
        incident_state,
        priority,
        category,
        subcategory,
        assignment_group,
        made_sla
    FROM incident_event_log
    ORDER BY number, sys_mod_count DESC, sys_updated_at DESC
),
lifecycle AS (
    SELECT
        number,
        MIN(opened_at)          AS opened_at,
        MAX(resolved_at)        AS resolved_at,
        MAX(closed_at)          AS closed_at,
        MAX(reassignment_count) AS max_reassignment,
        MAX(reopen_count)       AS max_reopen,
        COUNT(*)                AS event_count,
        BOOL_AND(made_sla)      AS made_sla_all_events
    FROM incident_event_log
    GROUP BY number
)
SELECT
    l.number,
    e.incident_state,
    e.priority,
    COALESCE(NULLIF(e.category, '?'),         'Unknown')    AS category,
    COALESCE(NULLIF(e.subcategory, '?'),      'Unknown')    AS subcategory,
    COALESCE(NULLIF(e.assignment_group, '?'), 'Unassigned') AS assignment_group,

    e.made_sla                                              AS made_sla_final,
    l.made_sla_all_events,
    CASE WHEN e.made_sla THEN 'Met SLA' ELSE 'Missed SLA' END AS sla_status,

    l.opened_at,
    l.resolved_at,
    l.closed_at,
    EXTRACT(YEAR FROM l.opened_at)::int                     AS opened_year,
    date_trunc('month', l.opened_at)::date                  AS opened_month,
    TO_CHAR(l.opened_at, 'FMMonth')                         AS month_name,

    CASE WHEN l.resolved_at >= l.opened_at
         THEN ROUND((EXTRACT(EPOCH FROM (l.resolved_at - l.opened_at)) / 3600)::numeric, 2)
    END                                                     AS resolution_hours,

    l.max_reassignment,
    CASE
        WHEN l.max_reassignment = 0 THEN '0'
        WHEN l.max_reassignment <= 2 THEN '1-2'
        WHEN l.max_reassignment <= 5 THEN '3-5'
        ELSE '6+'
    END                                                     AS reassignment_band,

    l.max_reopen,
    CASE WHEN l.max_reopen > 0 THEN 'Reopened' ELSE 'Not Reopened' END AS reopen_status,
    l.event_count
FROM lifecycle l
JOIN last_event e ON e.number = l.number;


/* ---------------------------------------------------------------------
   STEP 2. Validation - every check must pass
   --------------------------------------------------------------------- */

-- 2.1 One row per incident (expect 24,918 rows, 0 duplicates)
SELECT COUNT(*) AS rows_in_view,
       COUNT(DISTINCT number) AS distinct_incidents,
       COUNT(*) - COUNT(DISTINCT number) AS duplicates
FROM incident_level;

-- 2.2 Category totals must now add up to the incident count
SELECT SUM(n) AS priority_sum
FROM (SELECT COUNT(*) AS n FROM incident_level GROUP BY priority) x;

-- 2.3 Does "final event" give the same SLA answer as "any event missed"?
--     If rows appear where the two columns differ, decide which definition
--     you will defend and say so in the README.
SELECT made_sla_final, made_sla_all_events, COUNT(*) AS incidents
FROM incident_level
GROUP BY made_sla_final, made_sla_all_events
ORDER BY incidents DESC;

-- 2.4 Date range of the data (state this in your README)
SELECT MIN(opened_at) AS first_opened, MAX(opened_at) AS last_opened
FROM incident_level;

-- 2.5 Data quality log
SELECT
    COUNT(*) FILTER (WHERE resolved_at IS NULL)                 AS no_resolved_at,
    COUNT(*) FILTER (WHERE resolved_at < opened_at)             AS resolved_before_opened,
    COUNT(*) FILTER (WHERE closed_at   < opened_at)             AS closed_before_opened,
    COUNT(*) FILTER (WHERE category = 'Unknown')                AS unknown_category,
    COUNT(*) FILTER (WHERE assignment_group = 'Unassigned')     AS unassigned_group
FROM incident_level;


/* ---------------------------------------------------------------------
   STEP 3. KPI queries (all on incident_level)
   --------------------------------------------------------------------- */

-- 3.1 Incident volume by priority
SELECT priority, COUNT(*) AS incidents,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS share_pct
FROM incident_level
GROUP BY priority
ORDER BY incidents DESC;

-- 3.2 SLA compliance (final-event definition)
SELECT COUNT(*)                                             AS total_incidents,
       COUNT(*) FILTER (WHERE made_sla_final)               AS met_sla,
       COUNT(*) FILTER (WHERE NOT made_sla_final)           AS missed_sla,
       ROUND(100.0 * COUNT(*) FILTER (WHERE made_sla_final) / COUNT(*), 2) AS compliance_pct
FROM incident_level;

-- 3.3 SLA missed rate by priority  (tests the claim about Critical / High)
SELECT priority,
       COUNT(*)                                              AS incidents,
       COUNT(*) FILTER (WHERE NOT made_sla_final)            AS missed,
       ROUND(100.0 * COUNT(*) FILTER (WHERE NOT made_sla_final) / COUNT(*), 2) AS missed_pct
FROM incident_level
GROUP BY priority
ORDER BY priority;

-- 3.4 Resolution time by priority: average, median, 90th percentile
SELECT priority,
       COUNT(resolution_hours)                                              AS resolved_incidents,
       ROUND(AVG(resolution_hours), 1)                                      AS avg_hours,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY resolution_hours)::numeric, 1) AS median_hours,
       ROUND(PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY resolution_hours)::numeric, 1) AS p90_hours
FROM incident_level
GROUP BY priority
ORDER BY priority;

-- 3.5 Overall resolution time (average vs median)
SELECT ROUND(AVG(resolution_hours), 1) AS avg_hours,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY resolution_hours)::numeric, 1) AS median_hours
FROM incident_level;

-- 3.6 Category concentration (top 10, with cumulative share)
SELECT category,
       COUNT(*) AS incidents,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS share_pct,
       ROUND(100.0 * SUM(COUNT(*)) OVER (ORDER BY COUNT(*) DESC) / SUM(COUNT(*)) OVER (), 2) AS cumulative_pct
FROM incident_level
GROUP BY category
ORDER BY incidents DESC
LIMIT 10;

-- 3.7 Assignment group workload (group at the final event)
SELECT assignment_group,
       COUNT(*) AS incidents,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS share_pct
FROM incident_level
GROUP BY assignment_group
ORDER BY incidents DESC
LIMIT 10;

-- 3.8 Reassignment bands (max reassignments per incident)
SELECT reassignment_band, COUNT(*) AS incidents,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS share_pct
FROM incident_level
GROUP BY reassignment_band
ORDER BY reassignment_band;

-- 3.9 Do reassignments slow resolution?
SELECT reassignment_band,
       COUNT(*) AS incidents,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY resolution_hours)::numeric, 1) AS median_hours,
       ROUND(100.0 * COUNT(*) FILTER (WHERE NOT made_sla_final) / COUNT(*), 2)          AS missed_sla_pct
FROM incident_level
GROUP BY reassignment_band
ORDER BY reassignment_band;

-- 3.10 Reopened incidents
SELECT reopen_status, COUNT(*) AS incidents,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS share_pct
FROM incident_level
GROUP BY reopen_status;

-- 3.11 Monthly incident trend (by month opened)
SELECT opened_month, COUNT(*) AS incidents
FROM incident_level
GROUP BY opened_month
ORDER BY opened_month;


SELECT COUNT(*) AS incidents, COUNT(resolution_hours) AS with_value
FROM incident_level;
