import psycopg
from psycopg import Error
import os

# Forzar codificación UTF-8 para evitar problemas con tildes y la 'ñ' en Windows
os.environ["PGCLIENTENCODING"] = "UTF8"

# --- CONFIGURACIÓN DE LA BASE DE DATOS ---
DB_CONFIG = {
    "host": "localhost",
    "port": "5432",
    "dbname": "CENSO SISMICO",  # En psycopg3 el parámetro es "dbname", no "database"
    "user": "postgres",      
    "password": "sebas091202"
}

def conectar():
    """Establece la conexión y configura el search_path"""
    try:
        # 1. Conectar
        conn = psycopg.connect(**DB_CONFIG)
        
        # 2. Configurar el esquema (search_path) de forma segura
        with conn.cursor() as cur:
            cur.execute("SET search_path TO censo_sismico;")
        conn.commit() # Guardamos el cambio del search_path
        return conn
    except Error as e:
        print(f"\nError de conexión: {e}")
        return None

def registrar_persona(conn):
    print("\n--- REGISTRAR PERSONA EN CENSO ---")
    tipo_doc = input("Tipo documento (CC/TI/CE/PPT/RC): ").strip().upper()
    num_doc = input("Número de documento: ").strip()
    nombres = input("Nombres: ").strip()
    apellidos = input("Apellidos: ").strip()
    fecha_nac = input("Fecha nacimiento (YYYY-MM-DD): ").strip()
    sexo = input("Sexo (MASCULINO/FEMENINO): ").strip().upper()
    tel = input("Teléfono: ").strip()
    
    # Corregido: La consulta SQL estaba cortada en "telefono_cont"
    sql = """
        INSERT INTO persona (tipo_documento, numero_documento, nombres, apellidos, fecha_nacimiento, sexo, telefono_contacto)
        VALUES (%s, %s, %s, %s, %s, %s, %s)
        ON CONFLICT (tipo_documento, numero_documento)
        DO UPDATE SET telefono_contacto = EXCLUDED.telefono_contacto
        RETURNING id_persona;
    """
    try:
        with conn.cursor() as cur:
            cur.execute(sql, (tipo_doc, num_doc, nombres, apellidos, fecha_nac, sexo, tel))
            id_p = cur.fetchone()[0]
            conn.commit()
            print(f"[OK] Persona registrada/actualizada sin duplicidad. ID asignado: {id_p}")
    except Error as e:
        conn.rollback()
        print(f"[ERROR] No se pudo registrar: {e}")

def registrar_reporte_rectificacion(conn):
    print("\n--- REGISTRAR REPORTE O RECTIFICACIÓN TÉCNICA ---")
    id_evento = int(input("ID Evento Sísmico (ej. 2): "))
    id_muni = int(input("ID Municipio (ej. 1 Pereira, 2 Dosquebradas): "))
    id_fuente = int(input("ID Fuente Informante (ej. 1 Ciudadano, 2 Ingeniero): "))
    prev_txt = input("¿Corrige un reporte previo? Ingrese ID anterior (o Enter si es nuevo): ").strip()
    id_prev = int(prev_txt) if prev_txt else None
    canal = input("Canal (LLAMADA_123 / APP_MOVIL / ACTA_TECNICA): ").strip().upper()
    estado = input("Estado (PENDIENTE_VERIFICACION / CONFIRMADO / AMPLIADO): ").strip().upper()
    resumen = input("Resumen de hallazgos: ").strip()
    
    try:
        with conn.cursor() as cur:
            if id_prev:
                cur.execute("UPDATE reporte_dano SET estado_validacion = 'RECTIFICADO' WHERE id_reporte = %s;", (id_prev,))
            
            # Corregido: La consulta SQL estaba cortada en "esta"
            sql = """
                INSERT INTO reporte_dano (id_evento, id_municipio, id_fuente, id_reporte_anterior, canal_recepcion, estado_validacion, resumen_hallazgos)
                VALUES (%s, %s, %s, %s, %s, %s, %s) RETURNING id_reporte;
            """
            cur.execute(sql, (id_evento, id_muni, id_fuente, id_prev, canal, estado, resumen))
            nuevo_id = cur.fetchone()[0]
            conn.commit()
            print(f"[OK] Reporte #{nuevo_id} guardado con trazabilidad intacta.")
    except Error as e:
        conn.rollback()
        print(f"[ERROR] Transacción revertida: {e}")

def actualizar_estado_necesidad(conn):
    print("\n--- ACTUALIZAR ESTADO DE NECESIDAD DE ATENCIÓN ---")
    id_nec = int(input("ID de la Necesidad: "))
    nuevo_estado = input("Nuevo estado (PENDIENTE / EN_PROCESO / ATENDIDA): ").strip().upper()
    try:
        with conn.cursor() as cur:
            cur.execute("UPDATE necesidad_atencion SET estado_atencion = %s WHERE id_necesidad = %s;", (nuevo_estado, id_nec))
            if cur.rowcount == 0:
                print("[AVISO] No existe esa necesidad.")
            else:
                conn.commit()
                print("[OK] Estado actualizado correctamente.")
    except Error as e:
        conn.rollback()
        print(f"[ERROR] {e}")

def probar_bloqueo_borrado(conn):
    print("\n--- DEMOSTRACIÓN DE AUDITORÍA (INTENTO DE BORRADO FÍSICO) ---")
    id_rep = int(input("Ingrese ID de reporte que intenta borrar: "))
    try:
        with conn.cursor() as cur:
            cur.execute("DELETE FROM reporte_dano WHERE id_reporte = %s;", (id_rep,))
            conn.commit()
            print("[ALERTA] El registro fue borrado. (El trigger no está funcionando o no existe).")
    except Error as e:
        conn.rollback()
        print(f"[PROTECCIÓN ACTIVA] La base de datos bloqueó el borrado:\n{e}")

def consultar_vista_resumen(conn):
    print("\n--- RESUMEN EJECUTIVO POR EVENTO Y MUNICIPIO (SIN DOBLE CONTEO) ---")
    try:
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM vw_resumen_afectacion_municipio_evento;")
            filas = cur.fetchall()
            
        if not filas:
            print("No hay datos en la vista.")
            return
            
        for f in filas:
            # Asegúrate de que los índices (f[1], f[2], etc.) coincidan con las columnas de tu vista
            print(f"Evento: {f[1]} ({f[2]}) | Municipio: {f[3]} | Mercalli: {f[4]} | Personas: {f[6]} | Hogares: {f[7]}") 
    except Error as e:
        print(f"[ERROR] Al consultar la vista: {e}")

def menu():
    conn = conectar()
    if not conn:
        return # Si falla la conexión, no abre el menú

    while True:
        print("\n================ SISTEMA CENSO SÍSMICO UTP ================")
        print("1. Registrar / Actualizar Persona (Sin duplicidad)")
        print("2. Registrar Reporte o Rectificación Técnica")
        print("3. Actualizar Estado de Necesidad de Atención")
        print("4. Consultar Vista Consolidada por Municipio y Evento")
        print("5. Probar Trigger de No-Borrado (Auditoría)")
        print("0. Salir")
        op = input("Seleccione una opción: ").strip()
        
        if op == "1":
            registrar_persona(conn)
        elif op == "2":
            registrar_reporte_rectificacion(conn)
        elif op == "3":
            actualizar_estado_necesidad(conn)
        elif op == "4":
            consultar_vista_resumen(conn)
        elif op == "5":
            probar_bloqueo_borrado(conn)
        elif op == "0":
            conn.close()
            print("Conexión cerrada. ¡Hasta luego!")
            break
        else:
            print("Opción inválida.")

if __name__ == "__main__":
    menu()