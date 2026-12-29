from typing import Literal

from pydantic import Field, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    app_env: str = "development"
    database_url: str = "sqlite:///./marketplace.db"
    redis_url: str = "redis://localhost:6379/0"
    jwt_secret_key: str = Field(default="unsafe-development-secret-change-before-deploy", min_length=32)
    access_token_minutes: int = Field(default=60, gt=0)
    otp_ttl_minutes: int = Field(default=5, gt=0)
    dev_otp: str = "123456"
    cors_origins: str = "http://localhost:3000"
    # Outside services. Empty values keep the safe development fallbacks.
    msg91_auth_key: str = ""
    msg91_template_id: str = ""
    payment_provider: Literal["dev", "razorpay"] = "dev"
    razorpay_key_id: str = ""
    razorpay_key_secret: str = ""
    razorpay_webhook_secret: str = ""
    google_maps_api_key: str = ""
    # "claude" lets Claude read hard lists; "off" uses only the built-in reader.
    list_ai: Literal["off", "claude"] = "off"
    anthropic_api_key: str = ""
    fcm_service_account_file: str = ""
    maintenance_interval_seconds: int = Field(default=60, ge=5)

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    @property
    def is_development(self) -> bool:
        return self.app_env.lower() in {"development", "dev", "test"}

    @model_validator(mode="after")
    def require_deployment_secret(self):
        if not self.is_development and (
            self.jwt_secret_key == "unsafe-development-secret-change-before-deploy"
            or "replace-this" in self.jwt_secret_key
        ):
            raise ValueError("Set a unique JWT_SECRET_KEY before running outside development.")
        return self


settings = Settings()
