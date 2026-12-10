# Image de l'app d'exemple, construite par .github/workflows/livrer.yml pour linux/amd64.
# Image de base épinglée par digest (mise à jour par Dependabot) ; utilisateur non root à UID numérique : runAsNonRoot
# refuse un nom d'utilisateur.
FROM docker.io/library/python:3.15.0-slim@sha256:f5b92f2a669a4c347044f29367f31983280b648250ca94dea66f98c53bc87e58
ARG APP_VERSION=inconnue
ENV APP_VERSION=$APP_VERSION \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1
WORKDIR /app
COPY main.py .
USER 10001:10001
EXPOSE 8080
CMD ["python", "main.py"]
