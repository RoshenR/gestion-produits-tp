# Image de l'application PHP (Apache + extension PDO MySQL)
FROM php:8.3-apache

ARG APP_VERSION=dev
ENV APP_VERSION=${APP_VERSION}

LABEL org.opencontainers.image.title="gestion-produits-php" \
      org.opencontainers.image.version="${APP_VERSION}" \
      org.opencontainers.image.description="Application PHP de gestion des produits"

# Extension PDO MySQL utilisée par connect.php
RUN docker-php-ext-install pdo_mysql

# Configuration PHP : taille des uploads et dossier des sessions
# (dossier monté sur un volume partagé dans Kubernetes pour que
#  la session reste valide quel que soit le pod qui répond)
RUN { \
      echo 'upload_max_filesize = 20M'; \
      echo 'post_max_size = 25M'; \
      echo 'session.save_path = "/var/lib/php/sessions"'; \
    } > /usr/local/etc/php/conf.d/app.ini \
 && mkdir -p /var/lib/php/sessions \
 && chown www-data:www-data /var/lib/php/sessions

# Code de l'application
COPY --chown=www-data:www-data www/ /var/www/html/

# Le dossier uploads doit être accessible en écriture par Apache.
# Une copie des photos d'origine est gardée dans /opt/seed-uploads pour
# initialiser un volume vide (initContainer Kubernetes).
RUN mkdir -p /var/www/html/uploads \
 && cp -a /var/www/html/uploads /opt/seed-uploads \
 && chown -R www-data:www-data /var/www/html/uploads /opt/seed-uploads \
 && find /var/www/html -type d -exec chmod 755 {} + \
 && find /var/www/html -type f -exec chmod 644 {} + \
 && chmod 775 /var/www/html/uploads

VOLUME ["/var/www/html/uploads"]

EXPOSE 80

HEALTHCHECK --interval=30s --timeout=5s --retries=3 \
  CMD curl -fs http://localhost/version.php || exit 1
