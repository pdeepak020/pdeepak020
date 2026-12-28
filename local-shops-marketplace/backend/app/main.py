from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api.checkout_routes import router as checkout_router
from app.api.routes import router
from app.api.shopkeeper_routes import router as shopkeeper_router
from app.core.config import settings

app = FastAPI(
    title="Local Shops Marketplace API",
    description="Customer, shop and order APIs for the Delta 1, Greater Noida marketplace.",
    version="0.5.0",
)
app.add_middleware(
    CORSMiddleware,
    allow_origins=[origin.strip() for origin in settings.cors_origins.split(",") if origin.strip()],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)
app.include_router(router, prefix="/api/v1")
app.include_router(checkout_router, prefix="/api/v1")
app.include_router(shopkeeper_router, prefix="/api/v1")
