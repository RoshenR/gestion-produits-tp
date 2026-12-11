# Image de la base de données MySQL, initialisée avec le dump de l'application
FROM mysql:8.4

ARG APP_VERSION=dev
LABEL org.opencontainers.image.title="gestion-produits-db" \
      org.opencontainers.image.version="${APP_VERSION}" \
      org.opencontainers.image.description="Base MySQL de gestion des produits"

# Le dump d'origine commence par une ligne parasite "Enter password:"
# (sortie de mysqldump) qui ferait échouer l'import : on la retire.
COPY gestion_produits.sql /tmp/gestion_produits.sql
RUN sed '/^Enter password:/d' /tmp/gestion_produits.sql \
      > /docker-entrypoint-initdb.d/01-gestion_produits.sql \
 && rm /tmp/gestion_produits.sql

# Les scripts de /docker-entrypoint-initdb.d ne sont exécutés qu'au premier
# démarrage, quand le volume /var/lib/mysql est vide : les données sont
# ensuite conservées dans le volume persistant.
VOLUME ["/var/lib/mysql"]

EXPOSE 3306
