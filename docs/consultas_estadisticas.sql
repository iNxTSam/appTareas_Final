-- ============================================================
-- AppTareas - Consultas de estadísticas
-- Motor: PostgreSQL
-- Esquema: account, team, team_member, project, task,
--          task_assignee, subtask
-- Nota: las tareas usan borrado lógico (deleted_at).
-- Estas consultas son globales para el informe; no aplican el
-- filtro de visibilidad por cuenta/equipo que usa la API.
-- ============================================================


-- ============================================================
-- 1. TAREAS ACTIVAS POR ESTATUS
-- Activas = pendientes + en progreso (excluye completadas).
-- ============================================================
SELECT
    CASE t.status
        WHEN 'pendiente'  THEN 'Pendiente'
        WHEN 'en_progreso' THEN 'En progreso'
        ELSE t.status
    END AS estatus,
    COUNT(*) AS cantidad
FROM task t
WHERE t.deleted_at IS NULL
  AND t.status IN ('pendiente', 'en_progreso')
GROUP BY t.status
ORDER BY CASE t.status
    WHEN 'pendiente'  THEN 1
    WHEN 'en_progreso' THEN 2
    ELSE 3
END;


-- ============================================================
-- 2. TAREAS FINALIZADAS
-- ============================================================
SELECT
    COUNT(*) AS tareas_finalizadas,
    ROUND(
        100.0 * COUNT(*) / NULLIF(
            (SELECT COUNT(*) FROM task WHERE deleted_at IS NULL),
            0
        ),
        1
    ) AS porcentaje_del_total
FROM task
WHERE deleted_at IS NULL
  AND status = 'completada';


-- ============================================================
-- 3. TAREAS SEGÚN SU PRIORIDAD
-- Incluye el total y el desglose por estado.
-- ============================================================
SELECT
    CASE t.priority
        WHEN 'alta'  THEN 'Alta'
        WHEN 'media' THEN 'Media'
        WHEN 'baja'  THEN 'Baja'
        ELSE t.priority
    END AS prioridad,
    COUNT(*) AS total,
    COUNT(*) FILTER (WHERE t.status = 'pendiente')   AS pendientes,
    COUNT(*) FILTER (WHERE t.status = 'en_progreso') AS en_progreso,
    COUNT(*) FILTER (WHERE t.status = 'completada')  AS finalizadas
FROM task t
WHERE t.deleted_at IS NULL
GROUP BY t.priority
ORDER BY CASE t.priority
    WHEN 'alta'  THEN 1
    WHEN 'media' THEN 2
    WHEN 'baja'  THEN 3
    ELSE 4
END;


-- ============================================================
-- 4. PRODUCTIVIDAD DEL PROYECTO: ESTADOS VS TIEMPO
-- productividad_pct = tareas completadas / total de tareas.
-- inicio/fin = ventana de fechas de las tareas del proyecto.
-- duracion_promedio_dias incluye ambos extremos.
-- completadas_a_tiempo/tarde se comparan con end_date.
-- ============================================================
SELECT
    p.project_id,
    p.name AS proyecto,
    tm.name AS equipo,
    COUNT(t.task_id) AS total_tareas,
    COUNT(*) FILTER (WHERE t.status = 'pendiente')   AS pendientes,
    COUNT(*) FILTER (WHERE t.status = 'en_progreso') AS en_progreso,
    COUNT(*) FILTER (WHERE t.status = 'completada')  AS finalizadas,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE t.status = 'completada')
        / NULLIF(COUNT(t.task_id), 0),
        1
    ) AS productividad_pct,
    MIN(t.start_date) AS inicio,
    MAX(t.end_date)   AS fin,
    ROUND(AVG(t.end_date - t.start_date + 1), 1) AS duracion_promedio_dias,
    COUNT(*) FILTER (
        WHERE t.status = 'completada'
          AND t.completed_at::date <= t.end_date
    ) AS completadas_a_tiempo,
    COUNT(*) FILTER (
        WHERE t.status = 'completada'
          AND t.completed_at::date > t.end_date
    ) AS completadas_tarde,
    ROUND(
        AVG(t.completed_at::date - t.end_date) FILTER (
            WHERE t.status = 'completada'
              AND t.completed_at::date > t.end_date
        ),
        1
    ) AS retraso_promedio_dias
FROM project p
JOIN team tm
    ON tm.team_id = p.team_id
LEFT JOIN task t
    ON t.project_id = p.project_id
   AND t.deleted_at IS NULL
WHERE p.archived_at IS NULL
  AND tm.archived_at IS NULL
GROUP BY p.project_id, p.name, tm.name
ORDER BY p.name;


-- ============================================================
-- 5. CARGA DE TAREAS POR PERSONA
-- Una tarea con varios responsables cuenta para cada persona.
-- Se muestran también las personas sin tareas asignadas.
-- ============================================================
SELECT
    a.account_id,
    a.name AS persona,
    COUNT(DISTINCT t.task_id) AS tareas_asignadas,
    COUNT(DISTINCT t.task_id) FILTER (WHERE t.status = 'pendiente')   AS pendientes,
    COUNT(DISTINCT t.task_id) FILTER (WHERE t.status = 'en_progreso') AS en_progreso,
    COUNT(DISTINCT t.task_id) FILTER (WHERE t.status = 'completada')  AS finalizadas
FROM account a
LEFT JOIN task_assignee ta
    ON ta.account_id = a.account_id
LEFT JOIN task t
    ON t.task_id = ta.task_id
   AND t.deleted_at IS NULL
GROUP BY a.account_id, a.name
ORDER BY tareas_asignadas DESC, a.name;


-- ============================================================
-- 6. TAMAÑO DEL EQUIPO Y ROL DEL ENCARGADO
-- El encargado es team.owner_id; su rol sale de team_member.
-- ============================================================
SELECT
    tm.team_id,
    tm.name AS equipo,
    COUNT(DISTINCT member.account_id) AS tamano,
    owner.name AS encargado,
    COALESCE(owner_member.role, 'sin rol') AS rol_encargado
FROM team tm
JOIN account owner
    ON owner.account_id = tm.owner_id
LEFT JOIN team_member member
    ON member.team_id = tm.team_id
LEFT JOIN team_member owner_member
    ON owner_member.team_id = tm.team_id
   AND owner_member.account_id = tm.owner_id
WHERE tm.archived_at IS NULL
GROUP BY tm.team_id, tm.name, owner.name, owner_member.role
ORDER BY tm.name;


-- ============================================================
-- 7. RESUMEN GENERAL DE TAREAS
-- ============================================================
SELECT
    COUNT(*) AS total_tareas,
    COUNT(*) FILTER (WHERE status <> 'completada') AS activas,
    COUNT(*) FILTER (WHERE status = 'completada')  AS finalizadas,
    COUNT(*) FILTER (WHERE priority = 'alta')      AS prioridad_alta,
    COUNT(*) FILTER (WHERE priority = 'media')     AS prioridad_media,
    COUNT(*) FILTER (WHERE priority = 'baja')      AS prioridad_baja
FROM task
WHERE deleted_at IS NULL;
