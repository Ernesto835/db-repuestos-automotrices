# Diagramas ERD (Ingeniería Inversa)

En esta carpeta deben guardarse los diagramas generados directamente desde las herramientas CASE sobre la base de datos **`db_repuestos_automotrices`** (esquema `public`):

1. **`erd_dbeaver.png`** (o `.pdf` / `.svg`)
   - En **DBeaver**: conectarse a PostgreSQL `localhost:5432` -> base de datos `db_repuestos_automotrices` -> expandir `Schemas` -> `public` -> clic derecho en `Tables` -> **View Diagram** (o doble clic en `public` y pestaña **ER Diagram**).
   - Clic derecho en el diagrama -> **Save Diagram as Image** y guardar aquí como `erd_dbeaver.png`.

2. **`erd_pgadmin.png`**
   - En **pgAdmin 4**: clic derecho sobre la base de datos `db_repuestos_automotrices` -> **ERD For Database**.
   - Verificar que se visualicen las tablas, atributos, PK, FK y relaciones -> icono de cámara / **Download image** y guardar aquí como `erd_pgadmin.png`.
