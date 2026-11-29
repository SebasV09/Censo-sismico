-- ============================================================================
-- Script PostgreSQL: Censo Sísmico (DDL + DML corregidos)
-- Incluye creación de esquema, tablas, restricciones y carga de datos inicial
-- ============================================================================

-- Reinicia el esquema para garantizar una ejecución limpia y secuencias desde 1
DROP SCHEMA IF EXISTS censo_sismico CASCADE;
CREATE SCHEMA censo_sismico;
SET search_path TO censo_sismico;

-- ============================================================================
-- PARTE 1: DEFINICIÓN DE TABLAS (CREATE TABLE)
-- ============================================================================

-- 1. Territorio
CREATE TABLE departamento (
    id_departamento SERIAL PRIMARY KEY,
    codigo_dane VARCHAR(5) NOT NULL UNIQUE,
    nombre VARCHAR(80) NOT NULL UNIQUE
);

CREATE TABLE municipio (
    id_municipio SERIAL PRIMARY KEY,
    id_departamento INTEGER NOT NULL REFERENCES departamento(id_departamento),
    codigo_dane VARCHAR(10) NOT NULL UNIQUE,
    nombre VARCHAR(100) NOT NULL,
    poblacion_estimada INTEGER CHECK (poblacion_estimada IS NULL OR poblacion_estimada >= 0),
    CONSTRAINT uq_municipio_depto_nombre UNIQUE (id_departamento, nombre)
);

CREATE TABLE sector_zona (
    id_sector SERIAL PRIMARY KEY,
    id_municipio INTEGER NOT NULL REFERENCES municipio(id_municipio),
    nombre VARCHAR(100) NOT NULL,
    tipo_zona VARCHAR(20) NOT NULL,
    CONSTRAINT uq_sector_municipio_nombre UNIQUE (id_municipio, nombre)
);

-- 2. Eventos Sísmicos y Afectación Municipal
CREATE TABLE evento_sismico (
    id_evento SERIAL PRIMARY KEY,
    codigo_oficial VARCHAR(30) NOT NULL UNIQUE,
    nombre_evento VARCHAR(120) NOT NULL,
    fecha_hora TIMESTAMP NOT NULL,
    magnitud_mw NUMERIC(3,1),
    profundidad_km NUMERIC(6,2) NOT NULL,
    epicentro_descripcion VARCHAR(150) NOT NULL
);

CREATE TABLE afectacion_municipio (
    id_evento INTEGER NOT NULL REFERENCES evento_sismico(id_evento),
    id_municipio INTEGER NOT NULL REFERENCES municipio(id_municipio),
    intensidad_mercalli VARCHAR(10) NOT NULL,
    fecha_declaratoria DATE NOT NULL,
    estado_emergencia VARCHAR(25) NOT NULL,
    observaciones TEXT,
    PRIMARY KEY (id_evento, id_municipio)
);

-- 3. Predios, Viviendas y Habitaciones
CREATE TABLE predio_edificacion (
    id_predio SERIAL PRIMARY KEY,
    id_sector INTEGER NOT NULL REFERENCES sector_zona(id_sector),
    codigo_catastral VARCHAR(40) UNIQUE,
    direccion_estandar VARCHAR(150) NOT NULL,
    latitud NUMERIC(9,6),
    longitud NUMERIC(9,6)
);

CREATE TABLE unidad_vivienda (
    id_vivienda SERIAL PRIMARY KEY,
    id_predio INTEGER NOT NULL REFERENCES predio_edificacion(id_predio),
    identificador_interno VARCHAR(40) NOT NULL,
    tipo_vivienda VARCHAR(30) NOT NULL,
    material_predominante VARCHAR(40) NOT NULL,
    numero_pisos INTEGER NOT NULL CHECK (numero_pisos > 0),
    CONSTRAINT uq_vivienda_predio_identificador UNIQUE (id_predio, identificador_interno)
);

CREATE TABLE habitacion (
    id_habitacion SERIAL PRIMARY KEY,
    id_vivienda INTEGER NOT NULL REFERENCES unidad_vivienda(id_vivienda),
    codigo_habitacion VARCHAR(20) NOT NULL,
    uso_habitacion VARCHAR(30) NOT NULL,
    CONSTRAINT uq_habitacion_vivienda_codigo UNIQUE (id_vivienda, codigo_habitacion)
);

-- 4. Personas, Vulnerabilidades y Tenencia
CREATE TABLE persona (
    id_persona SERIAL PRIMARY KEY,
    tipo_documento VARCHAR(10) NOT NULL,
    numero_documento VARCHAR(25) NOT NULL,
    nombres VARCHAR(80) NOT NULL,
    apellidos VARCHAR(80) NOT NULL,
    fecha_nacimiento DATE NOT NULL,
    sexo VARCHAR(15) NOT NULL,
    telefono_contacto VARCHAR(25),
    CONSTRAINT uq_persona_documento UNIQUE (tipo_documento, numero_documento)
);

CREATE TABLE condicion_vulnerabilidad (
    id_condicion SERIAL PRIMARY KEY,
    nombre VARCHAR(60) NOT NULL UNIQUE,
    descripcion VARCHAR(200)
);

CREATE TABLE persona_vulnerabilidad (
    id_persona INTEGER NOT NULL REFERENCES persona(id_persona),
    id_condicion INTEGER NOT NULL REFERENCES condicion_vulnerabilidad(id_condicion),
    observacion VARCHAR(150),
    PRIMARY KEY (id_persona, id_condicion)
);

CREATE TABLE tenencia_vivienda (
    id_tenencia SERIAL PRIMARY KEY,
    id_vivienda INTEGER NOT NULL REFERENCES unidad_vivienda(id_vivienda),
    id_persona INTEGER NOT NULL REFERENCES persona(id_persona),
    tipo_tenencia VARCHAR(30) NOT NULL,
    municipio_residencia_propietario INTEGER REFERENCES municipio(id_municipio),
    fecha_inicio DATE NOT NULL,
    vigente BOOLEAN NOT NULL DEFAULT TRUE
);

-- 5. Hogares y Residencia por Evento
CREATE TABLE hogar (
    id_hogar SERIAL PRIMARY KEY,
    id_vivienda INTEGER NOT NULL REFERENCES unidad_vivienda(id_vivienda),
    id_evento INTEGER NOT NULL REFERENCES evento_sismico(id_evento),
    codigo_ficha_hogar VARCHAR(30) NOT NULL UNIQUE,
    comparte_gastos_vivienda BOOLEAN NOT NULL,
    observaciones VARCHAR(200)
);

CREATE TABLE residencia_persona_evento (
    id_residencia SERIAL PRIMARY KEY,
    id_evento INTEGER NOT NULL REFERENCES evento_sismico(id_evento),
    id_persona INTEGER NOT NULL REFERENCES persona(id_persona),
    id_hogar INTEGER NOT NULL REFERENCES hogar(id_hogar),
    id_vivienda INTEGER NOT NULL REFERENCES unidad_vivienda(id_vivienda),
    id_habitacion INTEGER REFERENCES habitacion(id_habitacion),
    rol_en_hogar VARCHAR(30) NOT NULL,
    condicion_ocupacion VARCHAR(30) NOT NULL,
    CONSTRAINT uq_residencia_evento_persona UNIQUE (id_evento, id_persona)
);

-- 6. Alojamientos Temporales, Estadías y Desplazamientos
CREATE TABLE alojamiento_temporal (
    id_alojamiento SERIAL PRIMARY KEY,
    id_municipio INTEGER NOT NULL REFERENCES municipio(id_municipio),
    id_sector INTEGER NOT NULL REFERENCES sector_zona(id_sector),
    nombre VARCHAR(120) NOT NULL,
    tipo_alojamiento VARCHAR(30) NOT NULL,
    capacidad_personas INTEGER NOT NULL CHECK (capacidad_personas > 0),
    estado_operativo VARCHAR(20) NOT NULL
);

CREATE TABLE estadia_alojamiento (
    id_estadia SERIAL PRIMARY KEY,
    id_evento INTEGER NOT NULL REFERENCES evento_sismico(id_evento),
    id_persona INTEGER NOT NULL REFERENCES persona(id_persona),
    id_alojamiento INTEGER NOT NULL REFERENCES alojamiento_temporal(id_alojamiento),
    fecha_ingreso DATE NOT NULL,
    fecha_salida DATE,
    estado_estadia VARCHAR(20) NOT NULL,
    CONSTRAINT chk_estadia_fechas CHECK (fecha_salida IS NULL OR fecha_salida >= fecha_ingreso)
);

CREATE TABLE desplazamiento_persona (
    id_desplazamiento SERIAL PRIMARY KEY,
    id_evento INTEGER NOT NULL REFERENCES evento_sismico(id_evento),
    id_persona INTEGER NOT NULL REFERENCES persona(id_persona),
    fecha_registro TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    situacion_post_evento VARCHAR(35) NOT NULL,
    id_municipio_destino INTEGER REFERENCES municipio(id_municipio),
    id_alojamiento_destino INTEGER REFERENCES alojamiento_temporal(id_alojamiento),
    observaciones VARCHAR(250)
);

-- 7. Infraestructura y Tramos
CREATE TABLE tipo_infraestructura (
    id_tipo_infra SERIAL PRIMARY KEY,
    nombre VARCHAR(60) NOT NULL UNIQUE
);

CREATE TABLE infraestructura (
    id_infraestructura SERIAL PRIMARY KEY,
    id_tipo_infra INTEGER NOT NULL REFERENCES tipo_infraestructura(id_tipo_infra),
    codigo_inventario VARCHAR(40) NOT NULL UNIQUE,
    nombre VARCHAR(120) NOT NULL,
    entidad_administradora VARCHAR(100) NOT NULL
);

CREATE TABLE infraestructura_municipio (
    id_infraestructura INTEGER NOT NULL REFERENCES infraestructura(id_infraestructura),
    id_municipio INTEGER NOT NULL REFERENCES municipio(id_municipio),
    tipo_vinculo VARCHAR(30) NOT NULL,
    PRIMARY KEY (id_infraestructura, id_municipio)
);

CREATE TABLE tramo_infraestructura (
    id_tramo SERIAL PRIMARY KEY,
    id_infraestructura INTEGER NOT NULL REFERENCES infraestructura(id_infraestructura),
    codigo_tramo VARCHAR(40) NOT NULL,
    descripcion_tramo VARCHAR(150) NOT NULL,
    km_inicio NUMERIC(7,2),
    km_fin NUMERIC(7,2),
    CONSTRAINT uq_tramo_infra_codigo UNIQUE (id_infraestructura, codigo_tramo),
    CONSTRAINT chk_tramo_km CHECK (km_inicio IS NULL OR km_fin IS NULL OR km_fin >= km_inicio)
);

-- 8. Fuentes, Reportes de Daño, Evaluaciones y Evidencias
CREATE TABLE fuente_informante (
    id_fuente SERIAL PRIMARY KEY,
    tipo_fuente VARCHAR(30) NOT NULL,
    nombre_reportante VARCHAR(120) NOT NULL,
    institucion VARCHAR(100),
    tarjeta_profesional VARCHAR(40),
    telefono VARCHAR(25)
);

CREATE TABLE reporte_dano (
    id_reporte SERIAL PRIMARY KEY,
    id_evento INTEGER NOT NULL REFERENCES evento_sismico(id_evento),
    id_municipio INTEGER NOT NULL REFERENCES municipio(id_municipio),
    id_fuente INTEGER NOT NULL REFERENCES fuente_informante(id_fuente),
    id_reporte_anterior INTEGER REFERENCES reporte_dano(id_reporte),
    fecha_hora_reporte TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    canal_recepcion VARCHAR(30) NOT NULL,
    estado_validacion VARCHAR(30) NOT NULL,
    resumen_general TEXT NOT NULL
);

CREATE TABLE detalle_evaluacion_vivienda (
    id_eval_vivienda SERIAL PRIMARY KEY,
    id_reporte INTEGER NOT NULL REFERENCES reporte_dano(id_reporte),
    id_vivienda INTEGER NOT NULL REFERENCES unidad_vivienda(id_vivienda),
    id_habitacion INTEGER REFERENCES habitacion(id_habitacion),
    nivel_dano VARCHAR(25) NOT NULL,
    es_habitable BOOLEAN NOT NULL,
    requiere_evacuacion BOOLEAN NOT NULL,
    observacion_tecnica TEXT
);

CREATE TABLE detalle_evaluacion_infraestructura (
    id_eval_infra SERIAL PRIMARY KEY,
    id_reporte INTEGER NOT NULL REFERENCES reporte_dano(id_reporte),
    id_infraestructura INTEGER NOT NULL REFERENCES infraestructura(id_infraestructura),
    id_tramo INTEGER REFERENCES tramo_infraestructura(id_tramo),
    nivel_dano VARCHAR(40) NOT NULL,
    porcentaje_afectacion NUMERIC(5,2) CHECK (porcentaje_afectacion IS NULL OR (porcentaje_afectacion >= 0 AND porcentaje_afectacion <= 100)),
    observacion_tecnica TEXT
);

CREATE TABLE consecuencia_infraestructura (
    id_consecuencia SERIAL PRIMARY KEY,
    id_eval_infra INTEGER NOT NULL REFERENCES detalle_evaluacion_infraestructura(id_eval_infra),
    id_sector_afectado INTEGER REFERENCES sector_zona(id_sector),
    tipo_consecuencia VARCHAR(40) NOT NULL,
    poblacion_estimada_afectada INTEGER CHECK (poblacion_estimada_afectada IS NULL OR poblacion_estimada_afectada >= 0),
    estado_consecuencia VARCHAR(30) NOT NULL
);

CREATE TABLE evidencia_multimedia (
    id_evidencia SERIAL PRIMARY KEY,
    id_reporte INTEGER NOT NULL REFERENCES reporte_dano(id_reporte),
    tipo_archivo VARCHAR(20) NOT NULL,
    ruta_almacenamiento VARCHAR(255) NOT NULL,
    descripcion VARCHAR(200),
    fecha_captura TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- 9. Organizaciones, Necesidades de Atención e Intervenciones
CREATE TABLE organizacion (
    id_organizacion SERIAL PRIMARY KEY,
    nombre VARCHAR(120) NOT NULL UNIQUE,
    tipo_organizacion VARCHAR(30) NOT NULL,
    telefono_emergencia VARCHAR(25)
);

CREATE TABLE necesidad_atencion (
    id_necesidad SERIAL PRIMARY KEY,
    id_evento INTEGER NOT NULL REFERENCES evento_sismico(id_evento),
    id_municipio INTEGER NOT NULL REFERENCES municipio(id_municipio),
    id_hogar INTEGER REFERENCES hogar(id_hogar),
    id_persona INTEGER REFERENCES persona(id_persona),
    id_infraestructura INTEGER REFERENCES infraestructura(id_infraestructura),
    categoria_necesidad VARCHAR(35) NOT NULL,
    prioridad VARCHAR(15) NOT NULL,
    estado_atencion VARCHAR(20) NOT NULL,
    descripcion VARCHAR(250) NOT NULL
);

CREATE TABLE intervencion_accion (
    id_intervencion SERIAL PRIMARY KEY,
    id_necesidad INTEGER NOT NULL REFERENCES necesidad_atencion(id_necesidad),
    id_organizacion INTEGER NOT NULL REFERENCES organizacion(id_organizacion),
    tipo_accion VARCHAR(40) NOT NULL,
    fecha_inicio DATE NOT NULL,
    fecha_fin DATE,
    estado_ejecucion VARCHAR(20) NOT NULL,
    resultado_detalle TEXT NOT NULL,
    CONSTRAINT chk_intervencion_fechas CHECK (fecha_fin IS NULL OR fecha_fin >= fecha_inicio)
);

-- ============================================================================
-- PARTE 2: CARGA DE DATOS INICIAL (INSERT)
-- ============================================================================

-- 1. Departamentos y Municipios
INSERT INTO departamento (codigo_dane, nombre) VALUES
('66', 'Risaralda'),
('63', 'Quindío');

INSERT INTO municipio (id_departamento, codigo_dane, nombre, poblacion_estimada) VALUES
(1, '66001', 'Pereira', 485000),
(1, '66170', 'Dosquebradas', 228000),
(1, '66682', 'Santa Rosa de Cabal', 81000),
(2, '63001', 'Armenia', 310000);

INSERT INTO sector_zona (id_municipio, nombre, tipo_zona) VALUES
(1, 'Comuna Cuba', 'URBANA'),
(1, 'Corregimiento La Florida', 'RURAL'),
(2, 'Barrio La Pradera', 'URBANA'),
(3, 'Vereda Santa Bárbara', 'RURAL');

-- 2. Dos Eventos Sísmicos en fechas distintas
INSERT INTO evento_sismico (codigo_oficial, nombre_evento, fecha_hora, magnitud_mw, profundidad_km, epicentro_descripcion) VALUES
('SGC-2025-0814', 'Sismo Eje Cafetero 2025', '2025-08-14 03:42:10', 5.3, 38.5, '12 km al noreste de Pereira'),
('SGC-2026-1022', 'Terremoto Risaralda 2026', '2026-10-22 14:15:00', 6.2, 29.0, '5 km al sur de Dosquebradas');

INSERT INTO afectacion_municipio (id_evento, id_municipio, intensidad_mercalli, fecha_declaratoria, estado_emergencia, observaciones) VALUES
(1, 1, 'V', '2025-08-14', 'CERRADA', 'Daños menores en fachadas y redes antiguas'),
(2, 1, 'VII', '2026-10-22', 'ACTIVA', 'Afectación severa en vivienda e infraestructura vial'),
(2, 2, 'VII', '2026-10-22', 'ACTIVA', 'Colapso parcial de estructuras en La Pradera'),
(2, 3, 'VI', '2026-10-23', 'ESTABILIZADA', 'Deslizamientos en vías rurales');

-- 3. Predios, Viviendas y Habitaciones (1 edificio con varios aptos y habitaciones separadas)
INSERT INTO predio_edificacion (id_sector, codigo_catastral, direccion_estandar, latitud, longitud) VALUES
(1, '66001-0102-0045', 'Calle 71 # 25-14 Edificio Los Álamos', 4.805120, -75.734510),
(3, '66170-0201-0088', 'Carrera 16 # 42-10 La Pradera', 4.835410, -75.672100);

INSERT INTO unidad_vivienda (id_predio, identificador_interno, tipo_vivienda, material_predominante, numero_pisos) VALUES
(1, 'Apto 101', 'APARTAMENTO', 'Mampostería Confinada', 4),
(1, 'Apto 202', 'APARTAMENTO', 'Mampostería Confinada', 4),
(2, 'Casa Única', 'CASA', 'Bahareque Encementado', 2);

INSERT INTO habitacion (id_vivienda, codigo_habitacion, uso_habitacion) VALUES
(1, 'HAB-101-A', 'DORMITORIO_FAMILIAR'),
(1, 'HAB-101-B', 'ARRIENDO_INDEPENDIENTE'),
(3, 'HAB-CASA-1', 'DORMITORIO_FAMILIAR');

-- 4. Personas y Vulnerabilidades (Incluye propietario en otro municipio y visitante)
INSERT INTO persona (tipo_documento, numero_documento, nombres, apellidos, fecha_nacimiento, sexo, telefono_contacto) VALUES
('CC', '1088234567', 'Carlos Andrés', 'Gómez Ríos', '1985-04-12', 'MASCULINO', '3104567890'),
('CC', '42115890', 'María Elena', 'Ríos de Gómez', '1954-09-20', 'FEMENINO', '3112233445'),
('TI', '1088998877', 'Sofía', 'Gómez Pérez', '2014-02-15', 'FEMENINO', NULL),
('CC', '75098123', 'Jorge Iván', 'Salazar Mejía', '1978-11-03', 'MASCULINO', '3209876543'),
('CC', '24567891', 'Lucía Fernanda', 'Ortiz Valencia', '1990-07-19', 'FEMENINO', '3156781234');

INSERT INTO condicion_vulnerabilidad (nombre, descripcion) VALUES
('ADULTO_MAYOR', 'Persona mayor de 60 años'),
('MENOR_EDAD', 'Niño, niña o adolescente menor de 18 años'),
('MOVILIDAD_REDUCIDA', 'Requiere apoyo físico para evacuación');

INSERT INTO persona_vulnerabilidad (id_persona, id_condicion, observacion) VALUES
(2, 1, 'Hipertensa'),
(2, 3, 'Usa bastón'),
(3, 2, 'Estudiante primaria');

-- Propietaria del Apto 101 vive en Armenia (id_municipio = 4)
INSERT INTO tenencia_vivienda (id_vivienda, id_persona, tipo_tenencia, municipio_residencia_propietario, fecha_inicio, vigente) VALUES
(1, 5, 'PROPIETARIO_OTRO_MUNICIPIO', 4, '2020-01-15', TRUE),
(1, 1, 'ARRENDATARIO', 1, '2023-06-01', TRUE);

-- 5. Hogares y Residencia por Evento (2 hogares en Apto 101 sin compartir gastos)
INSERT INTO hogar (id_vivienda, id_evento, codigo_ficha_hogar, comparte_gastos_vivienda, observaciones) VALUES
(1, 1, 'FCH-2025-001', FALSE, 'Hogar principal Sismo 2025'),
(1, 2, 'FCH-2026-101', FALSE, 'Familia Gómez - Apto 101'),
(1, 2, 'FCH-2026-102', FALSE, 'Arrendatario habitación independiente HAB-101-B');

-- Carlos fue afectado en 2025 y nuevamente en 2026; María Elena estaba de visita en 2026
INSERT INTO residencia_persona_evento (id_evento, id_persona, id_hogar, id_vivienda, id_habitacion, rol_en_hogar, condicion_ocupacion) VALUES
(1, 1, 1, 1, 1, 'JEFE_HOGAR', 'RESIDENTE_HABITUAL'),
(2, 1, 2, 1, 1, 'JEFE_HOGAR', 'RESIDENTE_HABITUAL'),
(2, 2, 2, 1, 1, 'FAMILIAR', 'VISITANTE_TEMPORAL'),
(2, 3, 2, 1, 1, 'HIJO', 'RESIDENTE_HABITUAL'),
(2, 4, 3, 1, 2, 'INQUILINO_INDIVIDUAL', 'RESIDENTE_HABITUAL');

-- 6. Alojamientos Temporales y Traslado entre Municipios (Pereira -> Dosquebradas)
INSERT INTO alojamiento_temporal (id_municipio, id_sector, nombre, tipo_alojamiento, capacidad_personas, estado_operativo) VALUES
(2, 3, 'Coliseo Municipal Dosquebradas', 'COLISEO', 250, 'ABIERTO');

INSERT INTO estadia_alojamiento (id_evento, id_persona, id_alojamiento, fecha_ingreso, estado_estadia) VALUES
(2, 1, 1, '2026-10-23', 'ACTIVA'),
(2, 2, 1, '2026-10-23', 'ACTIVA'),
(2, 3, 1, '2026-10-23', 'ACTIVA');

INSERT INTO desplazamiento_persona (id_evento, id_persona, situacion_post_evento, id_municipio_destino, id_alojamiento_destino, observaciones) VALUES
(2, 1, 'EN_ALOJAMIENTO_TEMPORAL', 2, 1, 'Evacuado desde Cuba Pereira hacia Coliseo Dosquebradas'),
(2, 2, 'EN_ALOJAMIENTO_TEMPORAL', 2, 1, 'Trasladada con su hijo Carlos'),
(2, 4, 'AUTOALBERGUE_FAMILIAR', 1, NULL, 'Se trasladó donde familiares en el centro de Pereira');

-- 7. Infraestructura (Viaducto conecta Pereira y Dosquebradas; Vía con múltiples tramos)
INSERT INTO tipo_infraestructura (nombre) VALUES
('PUENTE_VIADUCTO'),
('CARRETERA_VIA'),
('RED_ACUEDUCTO');

INSERT INTO infraestructura (id_tipo_infra, codigo_inventario, nombre, entidad_administradora) VALUES
(1, 'INV-PU-001', 'Viaducto César Gaviria Trujillo', 'INVIAS'),
(2, 'INV-VI-045', 'Vía Pereira - La Florida', 'Secretaría de Infraestructura Pereira');

INSERT INTO infraestructura_municipio (id_infraestructura, id_municipio, tipo_vinculo) VALUES
(1, 1, 'CONEXION_VIAL'),
(1, 2, 'CONEXION_VIAL'),
(2, 1, 'UBICACION_FISICA');

INSERT INTO tramo_infraestructura (id_infraestructura, codigo_tramo, descripcion_tramo, km_inicio, km_fin) VALUES
(1, 'TR-ESTRIBO-SUR', 'Estribo acceso Pereira', 0.00, 0.25),
(2, 'TR-KM4', 'Sector El Porvenir - Banca perdida', 4.10, 4.45),
(2, 'TR-KM7', 'Sector La Suiza - Deslizamiento talud', 7.00, 7.30);

-- 8. Fuentes, Reportes con Rectificación (Sin borrar) y Evidencias
INSERT INTO fuente_informante (tipo_fuente, nombre_reportante, institucion, tarjeta_profesional, telefono) VALUES
('CIUDADANO_LLAMADA', 'Vecino Anónimo Sector Cuba', NULL, NULL, '3001112233'),
('INGENIERO_TECNICO', 'Ing. Diana Patricia Castro', 'DIGER Pereira', 'TP-66202-19845', '3145556677');

-- Reporte 1: Llamada inicial sin verificar; Reporte 2: Dictamen técnico que rectifica el 1
INSERT INTO reporte_dano (id_evento, id_municipio, id_fuente, id_reporte_anterior, canal_recepcion, estado_validacion, resumen_general) VALUES
(2, 1, 1, NULL, 'LLAMADA_123', 'RECTIFICADO', 'Llamada ciudadana reporta supuesto colapso total del Edificio Los Álamos'),
(2, 1, 2, 1, 'ACTA_TECNICA', 'CONFIRMADO', 'Inspección técnica descarta colapso total; grietas estructurales severas en Apto 101, leve en Apto 202'),
(2, 1, 2, NULL, 'ACTA_TECNICA', 'CONFIRMADO', 'Evaluación vial en carretera a La Florida: dos tramos afectados');

INSERT INTO detalle_evaluacion_vivienda (id_reporte, id_vivienda, nivel_dano, es_habitable, requiere_evacuacion, observacion_tecnica) VALUES
(1, 1, 'COLAPSO_TOTAL', FALSE, TRUE, 'Reporte preliminar telefónico sin inspección'),
(2, 1, 'SEVERO_ROJO', FALSE, TRUE, 'Falla por cortante en muro estructural del primer piso; evacuación obligatoria'),
(2, 2, 'LEVE_VERDE', TRUE, FALSE, 'Fisuras superficiales en pañete, estructura estable');

INSERT INTO detalle_evaluacion_infraestructura (id_reporte, id_infraestructura, id_tramo, nivel_dano, porcentaje_afectacion, observacion_tecnica) VALUES
(3, 2, 2, 'INTRANSITABLE_FUERA_SERVICIO', 85.00, 'Pérdida de media banca por socavación'),
(3, 2, 3, 'RESTRINGIDA', 40.00, 'Paso a un carril por caída de material');

INSERT INTO consecuencia_infraestructura (id_eval_infra, id_sector_afectado, tipo_consecuencia, poblacion_estimada_afectada, estado_consecuencia) VALUES
(1, 2, 'COMUNIDAD_INCOMUNICADA', 3200, 'MITIGADA_PROVISIONAL');

INSERT INTO evidencia_multimedia (id_reporte, tipo_archivo, ruta_almacenamiento, descripcion) VALUES
(2, 'FOTOGRAFIA', '/evidencias/2026/rep2_grieta_muro_apto101.jpg', 'Grieta diagonal en muro de carga Apto 101'),
(3, 'ACTA_PDF', '/evidencias/2026/rep3_acta_via_florida.pdf', 'Acta técnica cierre Km 4+100');

-- 9. Organizaciones, Necesidades e Intervenciones
INSERT INTO organizacion (nombre, tipo_organizacion, telefono_emergencia) VALUES
('Cruz Roja Seccional Risaralda', 'SOCORRO', '6063251010'),
('Secretaría de Infraestructura Pereira', 'ALCALDIA', '6063248000');

INSERT INTO necesidad_atencion (id_evento, id_municipio, id_hogar, id_infraestructura, categoria_necesidad, prioridad, estado_atencion, descripcion) VALUES
(2, 1, 2, NULL, 'AYUDA_HUMANITARIA', 'CRITICA', 'ATENDIDA', 'Kits de aseo, colchonetas y alimentación para familia Gómez'),
(2, 1, 2, NULL, 'TECHO_TEMPORAL', 'ALTA', 'EN_PROCESO', 'Gestión de subsidio de arrendamiento temporal por 3 meses'),
(2, 1, NULL, 2, 'PASO_ALTERNO_VIAL', 'CRITICA', 'EN_PROCESO', 'Habilitación de variante rural mientras se construye muro de contención');

INSERT INTO intervencion_accion (id_necesidad, id_organizacion, tipo_accion, fecha_inicio, fecha_fin, estado_ejecucion, resultado_detalle) VALUES
(1, 1, 'ENTREGA_KIT_ALIMENTOS', '2026-10-23', '2026-10-23', 'COMPLETADA', 'Entregados 3 kits humanitarios en Coliseo Dosquebradas'),
(3, 2, 'HABILITACION_PASO_ALTERNO', '2026-10-24', NULL, 'EN_EJECUCION', 'Maquinaria amarilla habilitando trocha alterna veredal');


-- =====================================================================
-- VISTA 1: Consolidado ejecutivo sin doble conteo por Evento y Municipio
-- =====================================================================
CREATE OR REPLACE VIEW vw_resumen_afectacion_municipio_evento AS
SELECT
    e.codigo_oficial,
    e.nombre_evento,
    DATE(e.fecha_hora) AS fecha_sismo,
    m.nombre AS municipio,
    am.intensidad_mercalli,
    am.estado_emergencia,
    COUNT(DISTINCT rpe.id_persona) AS total_personas_censadas,
    COUNT(DISTINCT rpe.id_hogar) AS total_hogares_afectados,
    COUNT(DISTINCT rpe.id_vivienda) AS total_viviendas_censadas,
    COUNT(DISTINCT CASE WHEN ea.estado_estadia = 'ACTIVA' THEN ea.id_persona END) AS personas_en_albergues_activos
FROM evento_sismico e
JOIN afectacion_municipio am ON e.id_evento = am.id_evento
JOIN municipio m ON am.id_municipio = m.id_municipio
LEFT JOIN sector_zona sz ON sz.id_municipio = m.id_municipio
LEFT JOIN predio_edificacion pe ON pe.id_sector = sz.id_sector
LEFT JOIN unidad_vivienda uv ON uv.id_predio = pe.id_predio
LEFT JOIN residencia_persona_evento rpe ON rpe.id_vivienda = uv.id_vivienda AND rpe.id_evento = e.id_evento
LEFT JOIN estadia_alojamiento ea ON ea.id_persona = rpe.id_persona AND ea.id_evento = e.id_evento
GROUP BY e.codigo_oficial, e.nombre_evento, DATE(e.fecha_hora), m.nombre, am.intensidad_mercalli, am.estado_emergencia;

-- =====================================================================
-- VISTA 2: Trazabilidad completa de personas
-- =====================================================================
CREATE OR REPLACE VIEW vw_trazabilidad_personas_evento AS
SELECT
    e.nombre_evento,
    p.tipo_documento || '-' || p.numero_documento AS identificacion,
    p.nombres || ' ' || p.apellidos AS nombre_completo,
    m_origen.nombre AS municipio_residencia_previa,
    pe.direccion_estandar || ' (' || uv.identificador_interno || ')' AS vivienda_previa,
    h.codigo_ficha_hogar,
    rpe.condicion_ocupacion,
    dp.situacion_post_evento,
    COALESCE(m_dest.nombre, m_origen.nombre) AS municipio_ubicacion_actual,
    COALESCE(at.nombre, 'No aplica') AS alojamiento_temporal
FROM residencia_persona_evento rpe
JOIN evento_sismico e ON rpe.id_evento = e.id_evento
JOIN persona p ON rpe.id_persona = p.id_persona
JOIN hogar h ON rpe.id_hogar = h.id_hogar
JOIN unidad_vivienda uv ON rpe.id_vivienda = uv.id_vivienda
JOIN predio_edificacion pe ON uv.id_predio = pe.id_predio
JOIN sector_zona sz ON pe.id_sector = sz.id_sector
JOIN municipio m_origen ON sz.id_municipio = m_origen.id_municipio
LEFT JOIN desplazamiento_persona dp ON dp.id_persona = p.id_persona AND dp.id_evento = e.id_evento
LEFT JOIN municipio m_dest ON dp.id_municipio_destino = m_dest.id_municipio
LEFT JOIN alojamiento_temporal at ON dp.id_alojamiento_destino = at.id_alojamiento;

-- =====================================================================
-- VISTA 3: Dictamen vigente de viviendas
-- =====================================================================
CREATE OR REPLACE VIEW vw_dictamen_vigente_viviendas AS
SELECT
    e.nombre_evento,
    m.nombre AS municipio,
    sz.nombre AS barrio_vereda,
    pe.direccion_estandar,
    uv.identificador_interno,
    dev.nivel_dano,
    dev.es_habitable,
    dev.requiere_evacuacion,
    fi.nombre_reportante AS evaluador,
    fi.tipo_fuente,
    rd.fecha_hora_reporte
FROM detalle_evaluacion_vivienda dev
JOIN reporte_dano rd ON dev.id_reporte = rd.id_reporte
JOIN fuente_informante fi ON rd.id_fuente = fi.id_fuente
JOIN evento_sismico e ON rd.id_evento = e.id_evento
JOIN unidad_vivienda uv ON dev.id_vivienda = uv.id_vivienda
JOIN predio_edificacion pe ON uv.id_predio = pe.id_predio
JOIN sector_zona sz ON pe.id_sector = sz.id_sector
JOIN municipio m ON sz.id_municipio = m.id_municipio
WHERE rd.estado_validacion IN ('CONFIRMADO', 'AMPLIADO');

-- =====================================================================
-- VISTA 4: Infraestructura afectada por tramos
-- =====================================================================
CREATE OR REPLACE VIEW vw_infraestructura_tramos_consecuencias AS
SELECT
    e.nombre_evento,
    ti.nombre AS tipo_infraestructura,
    inf.nombre AS infraestructura,
    m.nombre AS municipio_vinculado,
    im.tipo_vinculo,
    COALESCE(tr.codigo_tramo || ' - ' || tr.descripcion_tramo, 'Estructura Completa') AS tramo_afectado,
    dei.nivel_dano,
    dei.porcentaje_afectacion,
    COALESCE(ci.tipo_consecuencia, 'Sin impacto comunitario reportado') AS consecuencia,
    COALESCE(ci.poblacion_estimada_afectada, 0) AS poblacion_impactada
FROM detalle_evaluacion_infraestructura dei
JOIN reporte_dano rd ON dei.id_reporte = rd.id_reporte
JOIN evento_sismico e ON rd.id_evento = e.id_evento
JOIN infraestructura inf ON dei.id_infraestructura = inf.id_infraestructura
JOIN tipo_infraestructura ti ON inf.id_tipo_infra = ti.id_tipo_infra
JOIN infraestructura_municipio im ON inf.id_infraestructura = im.id_infraestructura
JOIN municipio m ON im.id_municipio = m.id_municipio
LEFT JOIN tramo_infraestructura tr ON dei.id_tramo = tr.id_tramo
LEFT JOIN consecuencia_infraestructura ci ON ci.id_eval_infra = dei.id_eval_infra
WHERE rd.estado_validacion <> 'RECTIFICADO';

-- =====================================================================
-- VISTA 5: Auditoría de cadena de reportes y rectificaciones
-- NOTA: Revisa si tu columna es resumen_general o resumen_hallazgos
-- =====================================================================
CREATE OR REPLACE VIEW vw_auditoria_cadena_reportes AS
SELECT
    rd.id_reporte,
    e.nombre_evento,
    m.nombre AS municipio,
    rd.fecha_hora_reporte,
    fi.tipo_fuente,
    fi.nombre_reportante,
    rd.estado_validacion,
    rd.id_reporte_anterior AS corrige_al_reporte_id,
    rd_prev.resumen_general AS resumen_reporte_inicial, -- OJO AQUI
    rd.resumen_general AS resumen_actual,               -- OJO AQUI
    COUNT(em.id_evidencia) AS cantidad_evidencias
FROM reporte_dano rd
JOIN evento_sismico e ON rd.id_evento = e.id_evento
JOIN municipio m ON rd.id_municipio = m.id_municipio
JOIN fuente_informante fi ON rd.id_fuente = fi.id_fuente
LEFT JOIN reporte_dano rd_prev ON rd.id_reporte_anterior = rd_prev.id_reporte
LEFT JOIN evidencia_multimedia em ON em.id_reporte = rd.id_reporte
GROUP BY rd.id_reporte, e.nombre_evento, m.nombre, rd.fecha_hora_reporte, fi.tipo_fuente,
         fi.nombre_reportante, rd.estado_validacion, rd.id_reporte_anterior, rd_prev.resumen_general, rd.resumen_general;

-- =====================================================================
-- VISTA 6: Tablero de gestión (Necesidades e intervenciones)
-- =====================================================================
CREATE OR REPLACE VIEW vw_tablero_necesidades_intervenciones AS
SELECT
    e.nombre_evento,
    m.nombre AS municipio,
    na.id_necesidad,
    na.categoria_necesidad,
    na.prioridad,
    na.estado_atencion AS estado_necesidad,
    na.descripcion AS detalle_necesidad,
    COALESCE(org.nombre, 'Sin entidad asignada') AS organizacion_ejecutora,
    COALESCE(ia.tipo_accion, 'Pendiente de programar') AS accion_realizada,
    COALESCE(ia.estado_ejecucion, 'SIN_INICIAR') AS estado_accion,
    ia.resultado_detalle
FROM necesidad_atencion na
JOIN evento_sismico e ON na.id_evento = e.id_evento
JOIN municipio m ON na.id_municipio = m.id_municipio
LEFT JOIN intervencion_accion ia ON ia.id_necesidad = na.id_necesidad
LEFT JOIN organizacion org ON ia.id_organizacion = org.id_organizacion;


-- ============================================================================
-- TABLA DE BITÁCORA Y TRIGGERS DE INTEGRIDAD / AUDITORÍA
-- ============================================================================

-- Tabla de auditoría automática (registra qué rol modificó o eliminó qué registro)
CREATE TABLE IF NOT EXISTS auditoria_cambios (
    id_auditoria SERIAL PRIMARY KEY,
    tabla_afectada VARCHAR(60) NOT NULL,
    operacion VARCHAR(10) NOT NULL,
    id_registro INTEGER,
    usuario_bd VARCHAR(60) NOT NULL,
    fecha_hora TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    detalle TEXT
);

-- ----------------------------------------------------------------------------
-- TRIGGER 1: Inmutabilidad (bloquea borrado físico excepto para admin_censo)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_bloquear_borrado_auditoria()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    -- Permite el borrado físico únicamente si el usuario activo es admin_censo
    IF CURRENT_USER = 'admin_censo' OR pg_has_role(CURRENT_USER, 'admin_censo', 'member') THEN
        RETURN OLD;
    END IF;

    RAISE EXCEPTION 'AUDITORÍA: No se permite el borrado físico en la tabla %. Solo el rol admin_censo está autorizado.',
        TG_TABLE_NAME;
END;
$$;

DROP TRIGGER IF EXISTS trg_no_borrar_reporte_dano ON reporte_dano;
CREATE TRIGGER trg_no_borrar_reporte_dano
BEFORE DELETE ON reporte_dano
FOR EACH ROW EXECUTE FUNCTION fn_bloquear_borrado_auditoria();

DROP TRIGGER IF EXISTS trg_no_borrar_eval_vivienda ON detalle_evaluacion_vivienda;
CREATE TRIGGER trg_no_borrar_eval_vivienda
BEFORE DELETE ON detalle_evaluacion_vivienda
FOR EACH ROW EXECUTE FUNCTION fn_bloquear_borrado_auditoria();

DROP TRIGGER IF EXISTS trg_no_borrar_eval_infra ON detalle_evaluacion_infraestructura;
CREATE TRIGGER trg_no_borrar_eval_infra
BEFORE DELETE ON detalle_evaluacion_infraestructura
FOR EACH ROW EXECUTE FUNCTION fn_bloquear_borrado_auditoria();

DROP TRIGGER IF EXISTS trg_no_borrar_evidencia ON evidencia_multimedia;
CREATE TRIGGER trg_no_borrar_evidencia
BEFORE DELETE ON evidencia_multimedia
FOR EACH ROW EXECUTE FUNCTION fn_bloquear_borrado_auditoria();

-- ----------------------------------------------------------------------------
-- TRIGGER 2: Rectificación automática en cadena de reportes
-- Marca el reporte anterior como RECTIFICADO y valida que sea del mismo evento
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_rectificar_reporte_anterior()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_evento_previo INTEGER;
BEGIN
    IF NEW.id_reporte_anterior IS NOT NULL THEN
        SELECT id_evento INTO v_evento_previo
        FROM reporte_dano
        WHERE id_reporte = NEW.id_reporte_anterior;

        IF v_evento_previo IS NULL THEN
            RAISE EXCEPTION 'El reporte anterior #% no existe.', NEW.id_reporte_anterior;
        END IF;

        IF v_evento_previo <> NEW.id_evento THEN
            RAISE EXCEPTION 'Inconsistencia: no se puede rectificar un reporte de otro evento sísmico.';
        END IF;

        UPDATE reporte_dano
        SET estado_validacion = 'RECTIFICADO'
        WHERE id_reporte = NEW.id_reporte_anterior
          AND estado_validacion <> 'RECTIFICADO';
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_rectificar_reporte_anterior ON reporte_dano;
CREATE TRIGGER trg_rectificar_reporte_anterior
BEFORE INSERT ON reporte_dano
FOR EACH ROW EXECUTE FUNCTION fn_rectificar_reporte_anterior();

-- ----------------------------------------------------------------------------
-- TRIGGER 3: Consistencia Hogar - Evento - Vivienda - Habitación
-- Evita cruzar una persona con un hogar de otro evento o habitación ajena
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_validar_consistencia_residencia()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_hogar_evento INTEGER;
    v_hogar_vivienda INTEGER;
    v_hab_vivienda INTEGER;
BEGIN
    SELECT id_evento, id_vivienda
    INTO v_hogar_evento, v_hogar_vivienda
    FROM hogar
    WHERE id_hogar = NEW.id_hogar;

    IF v_hogar_evento <> NEW.id_evento OR v_hogar_vivienda <> NEW.id_vivienda THEN
        RAISE EXCEPTION 'Inconsistencia: el hogar #% pertenece al evento #% y vivienda #%.',
            NEW.id_hogar, v_hogar_evento, v_hogar_vivienda;
    END IF;

    IF NEW.id_habitacion IS NOT NULL THEN
        SELECT id_vivienda INTO v_hab_vivienda
        FROM habitacion
        WHERE id_habitacion = NEW.id_habitacion;

        IF v_hab_vivienda <> NEW.id_vivienda THEN
            RAISE EXCEPTION 'Inconsistencia: la habitación #% no pertenece a la vivienda #%.',
                NEW.id_habitacion, NEW.id_vivienda;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validar_consistencia_residencia ON residencia_persona_evento;
CREATE TRIGGER trg_validar_consistencia_residencia
BEFORE INSERT OR UPDATE ON residencia_persona_evento
FOR EACH ROW EXECUTE FUNCTION fn_validar_consistencia_residencia();

-- ----------------------------------------------------------------------------
-- TRIGGER 4: Control de aforo y doble estadía activa en alojamientos temporales
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_validar_capacidad_alojamiento()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_capacidad INTEGER;
    v_estado_op VARCHAR(20);
    v_ocupacion_actual INTEGER;
    v_estadias_persona INTEGER;
BEGIN
    IF NEW.estado_estadia = 'ACTIVA' THEN
        SELECT COUNT(*) INTO v_estadias_persona
        FROM estadia_alojamiento
        WHERE id_evento = NEW.id_evento
          AND id_persona = NEW.id_persona
          AND estado_estadia = 'ACTIVA'
          AND (TG_OP = 'INSERT' OR id_estadia <> NEW.id_estadia);

        IF v_estadias_persona > 0 THEN
            RAISE EXCEPTION 'La persona #% ya tiene una estadía ACTIVA en el evento #%.',
                NEW.id_persona, NEW.id_evento;
        END IF;

        SELECT capacidad_personas, estado_operativo
        INTO v_capacidad, v_estado_op
        FROM alojamiento_temporal
        WHERE id_alojamiento = NEW.id_alojamiento;

        IF v_estado_op <> 'ABIERTO' THEN
            RAISE EXCEPTION 'El alojamiento #% no está ABIERTO (estado actual: %).',
                NEW.id_alojamiento, v_estado_op;
        END IF;

        SELECT COUNT(*) INTO v_ocupacion_actual
        FROM estadia_alojamiento
        WHERE id_alojamiento = NEW.id_alojamiento
          AND estado_estadia = 'ACTIVA'
          AND (TG_OP = 'INSERT' OR id_estadia <> NEW.id_estadia);

        IF v_ocupacion_actual >= v_capacidad THEN
            RAISE EXCEPTION 'Aforo completo: el alojamiento #% alcanzó su capacidad máxima (%).',
                NEW.id_alojamiento, v_capacidad;
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validar_capacidad_alojamiento ON estadia_alojamiento;
CREATE TRIGGER trg_validar_capacidad_alojamiento
BEFORE INSERT OR UPDATE ON estadia_alojamiento
FOR EACH ROW EXECUTE FUNCTION fn_validar_capacidad_alojamiento();

-- ----------------------------------------------------------------------------
-- TRIGGER 5: Sincronización automática de estado entre Intervención y Necesidad
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_sincronizar_estado_necesidad()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_no_completadas INTEGER;
BEGIN
    IF NEW.estado_ejecucion = 'EN_EJECUCION' THEN
        UPDATE necesidad_atencion
        SET estado_atencion = 'EN_PROCESO'
        WHERE id_necesidad = NEW.id_necesidad
          AND estado_atencion = 'PENDIENTE';
    ELSIF NEW.estado_ejecucion = 'COMPLETADA' THEN
        SELECT COUNT(*) INTO v_no_completadas
        FROM intervencion_accion
        WHERE id_necesidad = NEW.id_necesidad
          AND estado_ejecucion <> 'COMPLETADA';

        IF v_no_completadas = 0 THEN
            UPDATE necesidad_atencion
            SET estado_atencion = 'ATENDIDA'
            WHERE id_necesidad = NEW.id_necesidad;
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sincronizar_estado_necesidad ON intervencion_accion;
CREATE TRIGGER trg_sincronizar_estado_necesidad
AFTER INSERT OR UPDATE ON intervencion_accion
FOR EACH ROW EXECUTE FUNCTION fn_sincronizar_estado_necesidad();

-- ----------------------------------------------------------------------------
-- TRIGGER 6: Bitácora automática (SECURITY DEFINER + SESSION_USER)
-- Audita INSERT, UPDATE y los DELETE autorizados a admin_censo
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_registrar_auditoria()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = censo_sismico, pg_temp
AS $$
DECLARE
    v_pk_col TEXT := TG_ARGV[0];
    v_datos JSONB;
    v_id_reg INTEGER;
BEGIN
    v_datos := to_jsonb(COALESCE(NEW, OLD));
    v_id_reg := NULLIF(v_datos ->> v_pk_col, '')::INTEGER;

    INSERT INTO censo_sismico.auditoria_cambios (
        tabla_afectada, operacion, id_registro, usuario_bd, detalle
    ) VALUES (
        TG_TABLE_NAME,
        TG_OP,
        v_id_reg,
        SESSION_USER,
        v_datos::TEXT
    );

    RETURN COALESCE(NEW, OLD);
END;
$$;

DROP TRIGGER IF EXISTS trg_auditoria_persona ON persona;
CREATE TRIGGER trg_auditoria_persona
AFTER INSERT OR UPDATE OR DELETE ON persona
FOR EACH ROW EXECUTE FUNCTION fn_registrar_auditoria('id_persona');

DROP TRIGGER IF EXISTS trg_auditoria_reporte_dano ON reporte_dano;
CREATE TRIGGER trg_auditoria_reporte_dano
AFTER INSERT OR UPDATE OR DELETE ON reporte_dano
FOR EACH ROW EXECUTE FUNCTION fn_registrar_auditoria('id_reporte');

DROP TRIGGER IF EXISTS trg_auditoria_necesidad ON necesidad_atencion;
CREATE TRIGGER trg_auditoria_necesidad
AFTER INSERT OR UPDATE OR DELETE ON necesidad_atencion
FOR EACH ROW EXECUTE FUNCTION fn_registrar_auditoria('id_necesidad');

DROP TRIGGER IF EXISTS trg_auditoria_estadia ON estadia_alojamiento;
CREATE TRIGGER trg_auditoria_estadia
AFTER INSERT OR UPDATE OR DELETE ON estadia_alojamiento
FOR EACH ROW EXECUTE FUNCTION fn_registrar_auditoria('id_estadia');


-- ============================================================================
-- PARTE 4: CREACIÓN DE ROLES DE LOGIN Y MATRIZ DE PERMISOS (RBAC)
-- ============================================================================

DO $$
BEGIN
    -- 1. Administrador
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'admin_censo') THEN
        CREATE ROLE admin_censo LOGIN PASSWORD 'AdminCenso2026!';
    END IF;

    -- 2. Rol operativo 1: Censador de campo
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'censador_campo') THEN
        CREATE ROLE censador_campo LOGIN PASSWORD 'Censador2026!';
    END IF;

    -- 3. Rol operativo 2: Evaluador técnico (ingeniería)
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'evaluador_tecnico') THEN
        CREATE ROLE evaluador_tecnico LOGIN PASSWORD 'Evaluador2026!';
    END IF;

    -- 4. Rol operativo 3: Coordinador de ayudas y albergues
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'coordinador_ayuda') THEN
        CREATE ROLE coordinador_ayuda LOGIN PASSWORD 'Coordinador2026!';
    END IF;

    -- 5. Rol operativo 4: Auditor de solo consulta
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'auditor_consulta') THEN
        CREATE ROLE auditor_consulta LOGIN PASSWORD 'Auditor2026!';
    END IF;

    -- Permiso de conexión sobre la base de datos actual
    EXECUTE format(
        'GRANT CONNECT ON DATABASE %I TO admin_censo, censador_campo, evaluador_tecnico, coordinador_ayuda, auditor_consulta',
        current_database()
    );
END
$$;

-- Configurar search_path automático al iniciar sesión con cada rol
ALTER ROLE admin_censo SET search_path TO censo_sismico;
ALTER ROLE censador_campo SET search_path TO censo_sismico;
ALTER ROLE evaluador_tecnico SET search_path TO censo_sismico;
ALTER ROLE coordinador_ayuda SET search_path TO censo_sismico;
ALTER ROLE auditor_consulta SET search_path TO censo_sismico;

-- Limpieza previa de permisos en el esquema para garantizar re-ejecución limpia
REVOKE ALL ON SCHEMA censo_sismico FROM admin_censo, censador_campo, evaluador_tecnico, coordinador_ayuda, auditor_consulta;
REVOKE ALL ON ALL TABLES IN SCHEMA censo_sismico FROM admin_censo, censador_campo, evaluador_tecnico, coordinador_ayuda, auditor_consulta;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA censo_sismico FROM admin_censo, censador_campo, evaluador_tecnico, coordinador_ayuda, auditor_consulta;

-- Acceso base al esquema
GRANT USAGE ON SCHEMA censo_sismico TO admin_censo, censador_campo, evaluador_tecnico, coordinador_ayuda, auditor_consulta;

-- ----------------------------------------------------------------------------
-- PERMISOS ROL 1: admin_censo (Administrador - acceso y operaciones totales)
-- ----------------------------------------------------------------------------
GRANT ALL PRIVILEGES ON SCHEMA censo_sismico TO admin_censo;
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA censo_sismico TO admin_censo;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA censo_sismico TO admin_censo;

-- ----------------------------------------------------------------------------
-- PERMISOS ROL 2: censador_campo (Censo poblacional, viviendas y hogares)
-- ----------------------------------------------------------------------------
GRANT SELECT ON
    departamento, municipio, sector_zona, evento_sismico,
    condicion_vulnerabilidad, alojamiento_temporal,
    vw_resumen_afectacion_municipio_evento,
    vw_trazabilidad_personas_evento
TO censador_campo;

GRANT SELECT, INSERT, UPDATE ON
    persona, persona_vulnerabilidad, predio_edificacion,
    unidad_vivienda, habitacion, tenencia_vivienda,
    hogar, residencia_persona_evento, desplazamiento_persona
TO censador_campo;

GRANT USAGE, SELECT ON SEQUENCE
    persona_id_persona_seq,
    predio_edificacion_id_predio_seq,
    unidad_vivienda_id_vivienda_seq,
    habitacion_id_habitacion_seq,
    tenencia_vivienda_id_tenencia_seq,
    hogar_id_hogar_seq,
    residencia_persona_evento_id_residencia_seq,
    desplazamiento_persona_id_desplazamiento_seq
TO censador_campo;

-- ----------------------------------------------------------------------------
-- PERMISOS ROL 3: evaluador_tecnico (Reportes, dictámenes e infraestructura)
-- ----------------------------------------------------------------------------
GRANT SELECT ON
    departamento, municipio, sector_zona, evento_sismico,
    predio_edificacion, unidad_vivienda, habitacion, tipo_infraestructura,
    vw_resumen_afectacion_municipio_evento,
    vw_dictamen_vigente_viviendas,
    vw_infraestructura_tramos_consecuencias,
    vw_auditoria_cadena_reportes
TO evaluador_tecnico;

GRANT SELECT, INSERT, UPDATE ON
    fuente_informante, reporte_dano,
    detalle_evaluacion_vivienda, detalle_evaluacion_infraestructura,
    consecuencia_infraestructura, evidencia_multimedia,
    infraestructura, infraestructura_municipio, tramo_infraestructura
TO evaluador_tecnico;

GRANT USAGE, SELECT ON SEQUENCE
    fuente_informante_id_fuente_seq,
    reporte_dano_id_reporte_seq,
    detalle_evaluacion_vivienda_id_eval_vivienda_seq,
    detalle_evaluacion_infraestructura_id_eval_infra_seq,
    consecuencia_infraestructura_id_consecuencia_seq,
    evidencia_multimedia_id_evidencia_seq,
    infraestructura_id_infraestructura_seq,
    tramo_infraestructura_id_tramo_seq
TO evaluador_tecnico;

-- ----------------------------------------------------------------------------
-- PERMISOS ROL 4: coordinador_ayuda (Albergues, necesidades e intervenciones)
-- ----------------------------------------------------------------------------
GRANT SELECT ON
    departamento, municipio, sector_zona, evento_sismico,
    persona, hogar, organizacion, infraestructura,
    vw_resumen_afectacion_municipio_evento,
    vw_trazabilidad_personas_evento,
    vw_tablero_necesidades_intervenciones
TO coordinador_ayuda;

GRANT SELECT, INSERT, UPDATE ON
    alojamiento_temporal, estadia_alojamiento, desplazamiento_persona,
    necesidad_atencion, intervencion_accion, afectacion_municipio
TO coordinador_ayuda;

GRANT USAGE, SELECT ON SEQUENCE
    alojamiento_temporal_id_alojamiento_seq,
    estadia_alojamiento_id_estadia_seq,
    desplazamiento_persona_id_desplazamiento_seq,
    necesidad_atencion_id_necesidad_seq,
    intervencion_accion_id_intervencion_seq
TO coordinador_ayuda;

-- ----------------------------------------------------------------------------
-- PERMISOS ROL 5: auditor_consulta (Solo lectura ejecutiva y auditoría)
-- ----------------------------------------------------------------------------
GRANT SELECT ON
    vw_resumen_afectacion_municipio_evento,
    vw_trazabilidad_personas_evento,
    vw_dictamen_vigente_viviendas,
    vw_infraestructura_tramos_consecuencias,
    vw_auditoria_cadena_reportes,
    vw_tablero_necesidades_intervenciones,
    auditoria_cambios
TO auditor_consulta;