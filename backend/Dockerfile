FROM composer:2 AS composer
FROM php:8.3-cli-bookworm

RUN apt-get update \
    && apt-get install -y --no-install-recommends git unzip libzip-dev \
    && docker-php-ext-install -j2 pdo_mysql zip \
    && rm -rf /var/lib/apt/lists/*

COPY --from=composer /usr/bin/composer /usr/local/bin/composer
ENV COMPOSER_ALLOW_SUPERUSER=1 COMPOSER_CACHE_DIR=/tmp/composer
WORKDIR /app
CMD ["sh", "-ec", "composer install --prefer-dist --no-interaction --no-progress && exec php artisan serve --host=0.0.0.0 --port=8000 --no-reload"]
