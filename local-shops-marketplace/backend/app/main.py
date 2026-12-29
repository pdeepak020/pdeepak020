from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api.admin_routes import router as admin_router
from app.api.catalogue_routes import router as catalogue_router
from app.api.checkout_routes import router as checkout_router
from app.api.community_routes import router as community_router
from app.api.growth_routes import router as growth_router
from app.api.rider_routes import router as rider_router
from app.api.order_routes import router as order_router
from app.api.routes import router
from app.api.shopkeeper_routes import router as shopkeeper_router
from app.api.engagement_routes import router as engagement_router
from app.api.stock_routes import router as stock_router
from app.core.config import settings
from app.worker import lifespan

app = FastAPI(
    title="MarketPlace API",
    description="Customer, shop and order APIs for the Delta 1, Greater Noida marketplace.",
    version="1.1.0",
    lifespan=lifespan,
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
app.include_router(growth_router, prefix="/api/v1")
app.include_router(rider_router, prefix="/api/v1")
app.include_router(admin_router, prefix="/api/v1")
app.include_router(community_router, prefix="/api/v1")
app.include_router(order_router, prefix="/api/v1")
app.include_router(engagement_router, prefix="/api/v1")
app.include_router(stock_router, prefix="/api/v1")
app.include_router(catalogue_router, prefix="/api/v1")
