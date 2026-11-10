-- Nexo — tablas de UN colegio. Se ejecuta dentro del esquema del colegio (c_<id>):
-- la aplicación reemplaza __ESQUEMA__ por el nombre del esquema. Es idempotente.
CREATE SCHEMA IF NOT EXISTS __ESQUEMA__;

CREATE TABLE IF NOT EXISTS __ESQUEMA__.secciones (
  id serial PRIMARY KEY,
  usuario_id int NOT NULL REFERENCES general.usuarios(id) ON DELETE CASCADE,
  nivel text NOT NULL,
  nombre text NOT NULL,
  asignatura_id int REFERENCES general.asignaturas(id) ON DELETE SET NULL,
  nota_aprobatoria numeric(5,2),
  anio smallint NOT NULL
);
CREATE INDEX IF NOT EXISTS secciones_usuario ON __ESQUEMA__.secciones (usuario_id);

CREATE TABLE IF NOT EXISTS __ESQUEMA__.estudiantes (
  id serial PRIMARY KEY,
  usuario_id int NOT NULL REFERENCES general.usuarios(id) ON DELETE CASCADE,
  cedula text NOT NULL,
  apellidos text NOT NULL,
  nombre text NOT NULL,
  fecha_nac date,
  genero char(1),
  encargado text NOT NULL DEFAULT '',
  telefono text NOT NULL DEFAULT '',
  extranjero smallint NOT NULL DEFAULT 0,
  activo smallint NOT NULL DEFAULT 1,
  UNIQUE (usuario_id, cedula)
);

CREATE TABLE IF NOT EXISTS __ESQUEMA__.matriculas (
  id serial PRIMARY KEY,
  estudiante_id int NOT NULL REFERENCES __ESQUEMA__.estudiantes(id) ON DELETE CASCADE,
  seccion_id int NOT NULL REFERENCES __ESQUEMA__.secciones(id) ON DELETE CASCADE,
  subgrupo text NOT NULL DEFAULT '',
  UNIQUE (estudiante_id, seccion_id)
);
CREATE INDEX IF NOT EXISTS matriculas_seccion ON __ESQUEMA__.matriculas (seccion_id);

CREATE TABLE IF NOT EXISTS __ESQUEMA__.periodos (
  id serial PRIMARY KEY,
  usuario_id int NOT NULL REFERENCES general.usuarios(id) ON DELETE CASCADE,
  numero smallint NOT NULL,
  nombre text NOT NULL,
  fecha_ini date,
  fecha_fin date,
  ponderado numeric(5,2) NOT NULL DEFAULT 50
);

CREATE TABLE IF NOT EXISTS __ESQUEMA__.lecciones (
  seccion_id int NOT NULL REFERENCES __ESQUEMA__.secciones(id) ON DELETE CASCADE,
  periodo_id int NOT NULL REFERENCES __ESQUEMA__.periodos(id) ON DELETE CASCADE,
  cantidad int NOT NULL DEFAULT 0,
  PRIMARY KEY (seccion_id, periodo_id)
);

CREATE TABLE IF NOT EXISTS __ESQUEMA__.componentes (
  id serial PRIMARY KEY,
  usuario_id int NOT NULL REFERENCES general.usuarios(id) ON DELETE CASCADE,
  nivel text NOT NULL,
  nombre text NOT NULL,
  porcentaje numeric(5,2) NOT NULL,
  tipo text NOT NULL DEFAULT 'puntos' CHECK (tipo IN ('puntos', 'indicadores', 'asistencia')),
  orden smallint NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS __ESQUEMA__.evaluaciones (
  id serial PRIMARY KEY,
  componente_id int NOT NULL REFERENCES __ESQUEMA__.componentes(id) ON DELETE CASCADE,
  seccion_id int NOT NULL REFERENCES __ESQUEMA__.secciones(id) ON DELETE CASCADE,
  periodo_id int NOT NULL REFERENCES __ESQUEMA__.periodos(id) ON DELETE CASCADE,
  nombre text NOT NULL,
  puntos_total numeric(6,2) NOT NULL DEFAULT 0,
  porcentaje numeric(5,2) NOT NULL,
  fecha date
);
CREATE INDEX IF NOT EXISTS evaluaciones_seccion ON __ESQUEMA__.evaluaciones (seccion_id, periodo_id);

-- Por evaluación y estudiante: puntos (evaluaciones por puntos), "no entregó" y observación
CREATE TABLE IF NOT EXISTS __ESQUEMA__.notas (
  evaluacion_id int NOT NULL REFERENCES __ESQUEMA__.evaluaciones(id) ON DELETE CASCADE,
  estudiante_id int NOT NULL REFERENCES __ESQUEMA__.estudiantes(id) ON DELETE CASCADE,
  puntos numeric(6,2),
  no_entrego boolean NOT NULL DEFAULT false,
  observacion text NOT NULL DEFAULT '',
  PRIMARY KEY (evaluacion_id, estudiante_id)
);

CREATE TABLE IF NOT EXISTS __ESQUEMA__.evaluacion_indicadores (
  evaluacion_id int NOT NULL REFERENCES __ESQUEMA__.evaluaciones(id) ON DELETE CASCADE,
  indicador_id int NOT NULL REFERENCES general.indicadores(id) ON DELETE CASCADE,
  PRIMARY KEY (evaluacion_id, indicador_id)
);

-- nivel: NULL = no se califica (no cuenta), 0 = no entregó, 1, 2, 3
CREATE TABLE IF NOT EXISTS __ESQUEMA__.valoraciones (
  evaluacion_id int NOT NULL REFERENCES __ESQUEMA__.evaluaciones(id) ON DELETE CASCADE,
  estudiante_id int NOT NULL REFERENCES __ESQUEMA__.estudiantes(id) ON DELETE CASCADE,
  indicador_id int NOT NULL REFERENCES general.indicadores(id) ON DELETE CASCADE,
  nivel smallint CHECK (nivel BETWEEN 0 AND 3),
  PRIMARY KEY (evaluacion_id, estudiante_id, indicador_id)
);

-- tipo: AI ausencia injustificada, AJ justificada, TI tardía injustificada, TJ tardía justificada
CREATE TABLE IF NOT EXISTS __ESQUEMA__.asistencia (
  id serial PRIMARY KEY,
  estudiante_id int NOT NULL REFERENCES __ESQUEMA__.estudiantes(id) ON DELETE CASCADE,
  seccion_id int NOT NULL REFERENCES __ESQUEMA__.secciones(id) ON DELETE CASCADE,
  fecha date NOT NULL,
  tipo text NOT NULL CHECK (tipo IN ('AI', 'AJ', 'TI', 'TJ')),
  lecciones smallint NOT NULL DEFAULT 1,
  observacion text NOT NULL DEFAULT '',
  UNIQUE (estudiante_id, seccion_id, fecha)
);
CREATE INDEX IF NOT EXISTS asistencia_seccion ON __ESQUEMA__.asistencia (seccion_id, fecha);

CREATE TABLE IF NOT EXISTS __ESQUEMA__.convocatorias (
  estudiante_id int NOT NULL REFERENCES __ESQUEMA__.estudiantes(id) ON DELETE CASCADE,
  seccion_id int NOT NULL REFERENCES __ESQUEMA__.secciones(id) ON DELETE CASCADE,
  nota1 numeric(5,2),
  nota2 numeric(5,2),
  PRIMARY KEY (estudiante_id, seccion_id)
);

-- Bitácora de comunicados enviados por WhatsApp
CREATE TABLE IF NOT EXISTS __ESQUEMA__.comunicados (
  id serial PRIMARY KEY,
  usuario_id int NOT NULL REFERENCES general.usuarios(id) ON DELETE CASCADE,
  estudiante_id int REFERENCES __ESQUEMA__.estudiantes(id) ON DELETE SET NULL,
  tipo text NOT NULL,
  referencia text NOT NULL DEFAULT '',
  telefono text NOT NULL DEFAULT '',
  mensaje text NOT NULL,
  creado timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS comunicados_usuario ON __ESQUEMA__.comunicados (usuario_id, creado);

-- v3.1: componentes fijos del SEA (clave) y calificaciones importadas
ALTER TABLE __ESQUEMA__.componentes ADD COLUMN IF NOT EXISTS clave text
  CHECK (clave IN ('tc', 'tareas', 'prueba', 'proyecto', 'asistencia'));
-- (el índice único de clave se redefinió en v3.11 por materia: componentes_materia)

-- Valor obtenido (en puntos del porcentaje) que reemplaza lo calculado para un componente,
-- p. ej. al traer el I periodo desde ReDDi o desde el SEA.
CREATE TABLE IF NOT EXISTS __ESQUEMA__.notas_importadas (
  estudiante_id int NOT NULL REFERENCES __ESQUEMA__.estudiantes(id) ON DELETE CASCADE,
  seccion_id int NOT NULL REFERENCES __ESQUEMA__.secciones(id) ON DELETE CASCADE,
  periodo_id int NOT NULL REFERENCES __ESQUEMA__.periodos(id) ON DELETE CASCADE,
  clave text NOT NULL,
  valor numeric(6,2) NOT NULL,
  creado timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (estudiante_id, seccion_id, periodo_id, clave)
);

-- v3.2: subgrupo de la sección (medio grupo de taller en 7.° a 9.°); NULL = sin subgrupo
ALTER TABLE __ESQUEMA__.secciones ADD COLUMN IF NOT EXISTS subgrupo text CHECK (subgrupo IN ('A', 'B'));
-- Sin duplicados exactos (misma sección, asignatura, año y subgrupo). Si un colegio ya tiene
-- duplicados, el índice no se crea ahí y la app sigue validando al crear o editar.
DO $$ BEGIN
  CREATE UNIQUE INDEX IF NOT EXISTS secciones_unica ON __ESQUEMA__.secciones
    (usuario_id, nivel, nombre, COALESCE(asignatura_id, 0), anio, COALESCE(subgrupo, ''));
EXCEPTION WHEN unique_violation THEN NULL;
END $$;

-- v3.3: lecciones impartidas cada día (se registran al guardar la asistencia). Su suma da las
-- lecciones efectivas; una fila en {S}.lecciones (por sección y periodo) es el ajuste manual del docente.
-- Antes cantidad = 0 en {S}.lecciones significaba "sin registrar": se limpia una sola vez, al crear la tabla nueva.
DO $$ BEGIN
  IF to_regclass('__ESQUEMA__.lecciones_dia') IS NULL THEN
    CREATE TABLE __ESQUEMA__.lecciones_dia (
      seccion_id int NOT NULL REFERENCES __ESQUEMA__.secciones(id) ON DELETE CASCADE,
      fecha date NOT NULL,
      cantidad smallint NOT NULL CHECK (cantidad >= 0),
      PRIMARY KEY (seccion_id, fecha)
    );
    DELETE FROM __ESQUEMA__.lecciones WHERE cantidad = 0;
  END IF;
END $$;

-- v3.4: el ajuste manual pasa a ser una corrección (ajuste) que se suma a las lecciones de cada día,
-- así el total sigue creciendo al registrar días nuevos. Se convierte una sola vez el total fijo anterior
-- (cantidad) en corrección; la columna cantidad queda sin uso.
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns
                 WHERE table_schema = '__ESQUEMA__' AND table_name = 'lecciones' AND column_name = 'ajuste') THEN
    ALTER TABLE __ESQUEMA__.lecciones ADD COLUMN ajuste int NOT NULL DEFAULT 0;
    UPDATE __ESQUEMA__.lecciones l SET ajuste = l.cantidad - COALESCE((
      SELECT SUM(d.cantidad) FROM __ESQUEMA__.lecciones_dia d JOIN __ESQUEMA__.periodos p ON p.id = l.periodo_id
      WHERE d.seccion_id = l.seccion_id AND (p.fecha_ini IS NULL OR d.fecha >= p.fecha_ini) AND (p.fecha_fin IS NULL OR d.fecha <= p.fecha_fin)), 0);
  END IF;
END $$;

-- v3.5: lo importado del SEA se guarda como evaluaciones reales (origen = 'sea'); 'auto' = segunda prueba
-- creada sola al importar solo la primera. tipo permite calificar por puntos una evaluación aunque el
-- componente sea por indicadores (las notas del SEA son puntos).
ALTER TABLE __ESQUEMA__.evaluaciones ADD COLUMN IF NOT EXISTS tipo text CHECK (tipo IN ('puntos', 'indicadores'));
ALTER TABLE __ESQUEMA__.evaluaciones ADD COLUMN IF NOT EXISTS origen text CHECK (origen IN ('sea', 'auto'));

-- v3.6: valor de la I prueba del II periodo (el SEA trae solo esa nota); la II prueba es el resto del componente
ALTER TABLE __ESQUEMA__.componentes ADD COLUMN IF NOT EXISTS prueba1 numeric(5,2);

-- v3.7: periodos sin fechas (creados así hasta ahora): se les pone el calendario semestral del curso lectivo
-- (I: 1 feb – 30 jun; II: 1 jul – 15 dic) para que cada pantalla sepa en qué periodo está y la asistencia
-- se cuente en el periodo correcto. Solo a docentes con exactamente dos periodos y ambos sin fechas.
UPDATE __ESQUEMA__.periodos p SET
  fecha_ini = CASE p.numero WHEN 1 THEN make_date(a.anio, 2, 1) ELSE make_date(a.anio, 7, 1) END,
  fecha_fin = CASE p.numero WHEN 1 THEN make_date(a.anio, 6, 30) ELSE make_date(a.anio, 12, 15) END
FROM (
  SELECT x.usuario_id, COALESCE((SELECT curso_lectivo FROM general.ajustes j WHERE j.usuario_id = x.usuario_id),
                                extract(year FROM now())::int) AS anio
  FROM __ESQUEMA__.periodos x GROUP BY x.usuario_id
  HAVING COUNT(*) = 2 AND bool_and(x.fecha_ini IS NULL AND x.fecha_fin IS NULL) AND array_agg(x.numero::int ORDER BY x.numero) = ARRAY[1, 2]
) a
WHERE p.usuario_id = a.usuario_id;

-- v3.9: bitácora del docente. Una minuta por sección y día (tipo 'minuta') y anotaciones sobre estudiantes
-- (tipo 'estudiante'). La fecha es la del día en que se empezó y no cambia al editar.
CREATE TABLE IF NOT EXISTS __ESQUEMA__.bitacora (
  id serial PRIMARY KEY,
  usuario_id int NOT NULL REFERENCES general.usuarios(id) ON DELETE CASCADE,
  seccion_id int NOT NULL REFERENCES __ESQUEMA__.secciones(id) ON DELETE CASCADE,
  fecha date NOT NULL,
  tipo text NOT NULL CHECK (tipo IN ('minuta', 'estudiante')),
  texto text NOT NULL DEFAULT '',
  creado timestamptz NOT NULL DEFAULT now(),
  actualizado timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS bitacora_minuta ON __ESQUEMA__.bitacora (seccion_id, fecha) WHERE tipo = 'minuta';
CREATE INDEX IF NOT EXISTS bitacora_dia ON __ESQUEMA__.bitacora (seccion_id, fecha);
-- Estudiantes mencionados (@) o elegidos en una anotación: así aparece también en su perfil
CREATE TABLE IF NOT EXISTS __ESQUEMA__.bitacora_estudiantes (
  bitacora_id int NOT NULL REFERENCES __ESQUEMA__.bitacora(id) ON DELETE CASCADE,
  estudiante_id int NOT NULL REFERENCES __ESQUEMA__.estudiantes(id) ON DELETE CASCADE,
  PRIMARY KEY (bitacora_id, estudiante_id)
);
CREATE INDEX IF NOT EXISTS bitacora_estudiante ON __ESQUEMA__.bitacora_estudiantes (estudiante_id);
-- Comunicados: por qué medio salió (WhatsApp, impreso para el cuaderno o ambos) y de qué sección
ALTER TABLE __ESQUEMA__.comunicados ADD COLUMN IF NOT EXISTS medio text NOT NULL DEFAULT 'whatsapp' CHECK (medio IN ('whatsapp', 'impreso', 'ambos'));
ALTER TABLE __ESQUEMA__.comunicados ADD COLUMN IF NOT EXISTS seccion_id int REFERENCES __ESQUEMA__.secciones(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS comunicados_estudiante ON __ESQUEMA__.comunicados (estudiante_id, creado);

-- v3.10: plan anual. Uno por subárea (asignatura), nivel y año; lo comparten todas las secciones de esa
-- subárea y nivel. Cada sección lleva su avance (temas vistos). Los atrasos quedan en la bitácora (tipo 'plan').
CREATE TABLE IF NOT EXISTS __ESQUEMA__.planes (
  id serial PRIMARY KEY,
  usuario_id int NOT NULL REFERENCES general.usuarios(id) ON DELETE CASCADE,
  asignatura_id int REFERENCES general.asignaturas(id) ON DELETE SET NULL,
  nivel text NOT NULL,
  anio smallint NOT NULL,
  tolerancia smallint NOT NULL DEFAULT 7,          -- días de gracia antes de avisar un atraso
  seguimiento_desde date NOT NULL DEFAULT CURRENT_DATE, -- los temas que terminaban antes no generan aviso
  archivo_nombre text,
  archivo_tipo text,
  archivo bytea,                                   -- el plan original, para descargarlo
  borrador jsonb,                                  -- tablas leídas del archivo mientras se eligen las columnas
  creado timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS planes_unico ON __ESQUEMA__.planes (usuario_id, COALESCE(asignatura_id, 0), nivel, anio);
CREATE TABLE IF NOT EXISTS __ESQUEMA__.plan_temas (
  id serial PRIMARY KEY,
  plan_id int NOT NULL REFERENCES __ESQUEMA__.planes(id) ON DELETE CASCADE,
  orden int NOT NULL DEFAULT 0,
  unidad text NOT NULL DEFAULT '',
  tema text NOT NULL DEFAULT '',
  inicio date,
  fin date,
  horas numeric(6,1)
);
CREATE INDEX IF NOT EXISTS plan_temas_plan ON __ESQUEMA__.plan_temas (plan_id, orden);
CREATE TABLE IF NOT EXISTS __ESQUEMA__.plan_avance (
  seccion_id int NOT NULL REFERENCES __ESQUEMA__.secciones(id) ON DELETE CASCADE,
  tema_id int NOT NULL REFERENCES __ESQUEMA__.plan_temas(id) ON DELETE CASCADE,
  fecha date NOT NULL,
  PRIMARY KEY (seccion_id, tema_id)
);
CREATE TABLE IF NOT EXISTS __ESQUEMA__.plan_alertas (
  seccion_id int NOT NULL REFERENCES __ESQUEMA__.secciones(id) ON DELETE CASCADE,
  tema_id int NOT NULL REFERENCES __ESQUEMA__.plan_temas(id) ON DELETE CASCADE,
  bitacora_id int REFERENCES __ESQUEMA__.bitacora(id) ON DELETE SET NULL,
  detectado date NOT NULL,
  resuelto date,
  PRIMARY KEY (seccion_id, tema_id)
);
ALTER TABLE __ESQUEMA__.bitacora DROP CONSTRAINT IF EXISTS bitacora_tipo_check;
ALTER TABLE __ESQUEMA__.bitacora ADD CONSTRAINT bitacora_tipo_check CHECK (tipo IN ('minuta', 'estudiante', 'plan'));

-- v3.11: los componentes son por nivel Y materia (asignatura), porque el MEP fija porcentajes distintos por materia.
-- Los componentes existentes (por nivel) se copian a cada materia que se usa en ese nivel y sus evaluaciones
-- pasan a la copia de su materia; nada se pierde.
ALTER TABLE __ESQUEMA__.componentes ADD COLUMN IF NOT EXISTS asignatura_id int REFERENCES general.asignaturas(id) ON DELETE SET NULL;
DROP INDEX IF EXISTS __ESQUEMA__.componentes_clave;
DO $$
DECLARE
  g record; a record; c record; nuevo int; quedan boolean;
BEGIN
  IF EXISTS (SELECT 1 FROM general.meta WHERE clave = 'componentes_materia:__ESQUEMA__') THEN RETURN; END IF;
  FOR g IN SELECT DISTINCT usuario_id, nivel FROM __ESQUEMA__.componentes WHERE asignatura_id IS NULL LOOP
    FOR a IN SELECT DISTINCT s.asignatura_id FROM __ESQUEMA__.secciones s
             WHERE s.usuario_id = g.usuario_id AND s.nivel = g.nivel AND s.asignatura_id IS NOT NULL LOOP
      FOR c IN SELECT * FROM __ESQUEMA__.componentes WHERE usuario_id = g.usuario_id AND nivel = g.nivel AND asignatura_id IS NULL LOOP
        INSERT INTO __ESQUEMA__.componentes (usuario_id, nivel, asignatura_id, nombre, porcentaje, tipo, orden, clave, prueba1)
          VALUES (c.usuario_id, c.nivel, a.asignatura_id, c.nombre, c.porcentaje, c.tipo, c.orden, c.clave, c.prueba1) RETURNING id INTO nuevo;
        UPDATE __ESQUEMA__.evaluaciones e SET componente_id = nuevo FROM __ESQUEMA__.secciones s
          WHERE e.componente_id = c.id AND s.id = e.seccion_id AND s.asignatura_id = a.asignatura_id;
      END LOOP;
    END LOOP;
    -- Si ninguna sección de ese nivel queda sin materia, los originales sobran
    SELECT EXISTS (SELECT 1 FROM __ESQUEMA__.secciones s WHERE s.usuario_id = g.usuario_id AND s.nivel = g.nivel AND s.asignatura_id IS NULL) INTO quedan;
    IF NOT quedan THEN
      DELETE FROM __ESQUEMA__.componentes x WHERE x.usuario_id = g.usuario_id AND x.nivel = g.nivel AND x.asignatura_id IS NULL
        AND NOT EXISTS (SELECT 1 FROM __ESQUEMA__.evaluaciones e WHERE e.componente_id = x.id)
        AND EXISTS (SELECT 1 FROM __ESQUEMA__.secciones s WHERE s.usuario_id = g.usuario_id AND s.nivel = g.nivel);
    END IF;
  END LOOP;
  INSERT INTO general.meta VALUES ('componentes_materia:__ESQUEMA__', '1') ON CONFLICT DO NOTHING;
END $$;
CREATE UNIQUE INDEX IF NOT EXISTS componentes_materia ON __ESQUEMA__.componentes (usuario_id, nivel, COALESCE(asignatura_id, 0), clave) WHERE clave IS NOT NULL;
-- Evaluaciones creadas solas según el reglamento al crear la sección (pruebas repartidas, proyecto…)
ALTER TABLE __ESQUEMA__.evaluaciones DROP CONSTRAINT IF EXISTS evaluaciones_origen_check;
ALTER TABLE __ESQUEMA__.evaluaciones ADD CONSTRAINT evaluaciones_origen_check CHECK (origen IN ('sea', 'auto', 'plan'));

-- v3.12: cuántas evaluaciones pide el reglamento en cada componente (p. ej. 3 tareas, 2 pruebas).
ALTER TABLE __ESQUEMA__.componentes ADD COLUMN IF NOT EXISTS cantidad int;
-- Los componentes ya creados toman la cantidad de la regla del MEP de su materia (año más reciente)
UPDATE __ESQUEMA__.componentes c SET cantidad = (k.v->>'cantidad')::int
  FROM general.asignaturas a
  JOIN general.reac_reglas r ON r.codigo = a.regla AND r.anio = (SELECT MAX(anio) FROM general.reac_reglas x WHERE x.codigo = a.regla)
  CROSS JOIN LATERAL jsonb_array_elements(r.componentes) AS k(v)
  WHERE c.asignatura_id = a.id AND c.cantidad IS NULL AND k.v->>'clave' = c.clave AND (k.v->>'cantidad') IS NOT NULL AND (k.v->>'pct')::numeric = c.porcentaje;
