from fastapi import FastAPI, File, UploadFile, HTTPException
import pytesseract
from PIL import Image
import io
import sys
import os

app = FastAPI(title="OCR Service", version="1.0.0")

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
        "service": "ocr-service"
    }

@app.post("/ocr")
async def ocr_process(file: UploadFile = File(...)):
    try:
        # Read image file
        contents = await file.read()
        image = Image.open(io.BytesIO(contents))
        
        # Perform OCR using Tesseract
        # Tesseract is expected to be in path or configure pytesseract.pytesseract.tesseract_cmd
        text = pytesseract.image_to_string(image)
        
        return {"text": text.strip(), "filename": file.filename}
        
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=5000)
