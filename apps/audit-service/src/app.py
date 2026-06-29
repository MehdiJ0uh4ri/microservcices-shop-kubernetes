from fastapi import FastAPI, HTTPException, Body, Request
from pydantic import BaseModel
import psycopg2
from psycopg2.extras import RealDictCursor
import os
import time
from datetime import datetime, timezone

app = FastAPI(title="Audit Service", version="1.0.0")

# Database configuration
DB_HOST = os.getenv("DB_HOST", "localhost")
DB_NAME = os.getenv("DB_NAME", "auditdb")
DB_USER = os.getenv("DB_USER", "audituser")
_DB_PASSWORD_FILE = "/vault/secrets/db-password"
if os.path.exists(_DB_PASSWORD_FILE):
    with open(_DB_PASSWORD_FILE, "r") as f:
        DB_PASSWORD = f.read().strip()
else:
    DB_PASSWORD = os.getenv("DB_PASSWORD", "auditpassword")

def get_db_connection():
    try:
        conn = psycopg2.connect(
            host=DB_HOST,
            database=DB_NAME,
            user=DB_USER,
            password=DB_PASSWORD
        )
        return conn
    except Exception as e:
        print(f"Error connecting to DB: {e}")
        return None

class AuditEvent(BaseModel):
    type: str # 'checkout', 'add-to-cart', 'payment'
    userId: str
    orderId: str
    timestamp: str # ISO format preferred

@app.get("/health")
def health_check():
    return {"status": "ok"}

@app.get("/info")
def info():
    return {
        "pod_name": os.getenv("POD_NAME", "local"),
        "pod_ip": os.getenv("POD_IP", "127.0.0.1"),
        "namespace": os.getenv("POD_NAMESPACE", "default"),
        "node_name": os.getenv("NODE_NAME", "local-node"),
        "service": "audit-service"
    }

@app.post("/events")
def create_event(event: AuditEvent):
    conn = get_db_connection()
    if not conn:
        raise HTTPException(status_code=500, detail="Database connection failed")
    
    try:
        cur = conn.cursor()
        cur.execute(
            "INSERT INTO events (type, user_id, order_id, timestamp) VALUES (%s, %s, %s, %s)",
            (event.type, event.userId, event.orderId, event.timestamp)
        )
        conn.commit()
        cur.close()
        conn.close()
        return {"status": "created"}
    except Exception as e:
        conn.close()
        raise HTTPException(status_code=500, detail=str(e))

def _attr_value(attrs, key):
    for a in attrs or []:
        if a.get("key") == key:
            v = a.get("value", {})
            return v.get("stringValue") or v.get("intValue") or v.get("doubleValue")
    return None


@app.post("/v1/traces")
async def ingest_traces(request: Request):
    """OTLP HTTP traces endpoint. Inserts one audit event per filtered span.

    Pre-filtering is done by the OTel Collector (only checkoutservice PlaceOrder
    spans reach here), so any span received is treated as a 'checkout' event.
    """
    try:
        body = await request.json()
    except Exception as exc:
        raise HTTPException(status_code=400, detail=f"Invalid JSON: {exc}")

    inserted = 0
    conn = get_db_connection()
    if not conn:
        raise HTTPException(status_code=500, detail="Database connection failed")

    try:
        cur = conn.cursor()
        for rs in body.get("resourceSpans", []):
            res_attrs = rs.get("resource", {}).get("attributes", [])
            service = _attr_value(res_attrs, "service.name") or "unknown"
            for ss in rs.get("scopeSpans", []):
                for span in ss.get("spans", []):
                    sp_attrs = span.get("attributes", [])
                    user_id = (
                        _attr_value(sp_attrs, "app.user.id")
                        or _attr_value(sp_attrs, "user_id")
                        or "unknown"
                    )
                    order_id = (
                        _attr_value(sp_attrs, "app.order.id")
                        or _attr_value(sp_attrs, "order_id")
                        or span.get("spanId", "unknown")
                    )
                    start_ns = int(span.get("startTimeUnixNano") or 0)
                    ts = (
                        datetime.fromtimestamp(start_ns / 1e9, tz=timezone.utc).isoformat()
                        if start_ns
                        else datetime.now(timezone.utc).isoformat()
                    )
                    cur.execute(
                        "INSERT INTO events (type, user_id, order_id, timestamp) VALUES (%s, %s, %s, %s)",
                        ("checkout", str(user_id), str(order_id), ts),
                    )
                    inserted += 1
        conn.commit()
        cur.close()
        conn.close()
        return {"status": "ok", "inserted": inserted, "source": service}
    except Exception as e:
        conn.close()
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/events")
def get_events(orderId: str = None):
    conn = get_db_connection()
    if not conn:
        raise HTTPException(status_code=500, detail="Database connection failed")
    
    try:
        cur = conn.cursor(cursor_factory=RealDictCursor)
        if orderId:
            cur.execute("SELECT * FROM events WHERE order_id = %s", (orderId,))
        else:
            cur.execute("SELECT * FROM events ORDER BY timestamp DESC LIMIT 100")
        
        events = cur.fetchall()
        cur.close()
        conn.close()
        return events
    except Exception as e:
        conn.close()
        raise HTTPException(status_code=500, detail=str(e))

# Initialize DB table
def init_db():
    # Simple retry logic preferably
    for i in range(5):
        conn = get_db_connection()
        if conn:
            try:
                cur = conn.cursor()
                cur.execute("""
                    CREATE TABLE IF NOT EXISTS events (
                        id SERIAL PRIMARY KEY,
                        type VARCHAR(50),
                        user_id VARCHAR(50),
                        order_id VARCHAR(50),
                        timestamp VARCHAR(50)
                    )
                """)
                conn.commit()
                cur.close()
                conn.close()
                print("Database initialized.")
                break
            except Exception as e:
                print(f"Error initializing DB: {e}")
        time.sleep(5)

if __name__ == "__main__":
    import uvicorn
    # Start DB init in background or before server start
    # For simplicity, we run it here, might block startup if DB is not ready
    init_db()
    uvicorn.run(app, host="0.0.0.0", port=8080)
