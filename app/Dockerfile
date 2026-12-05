# Image de l'app d'exemple, construite par .github/workflows/construire.yml pour linux/amd64.
# Image de base épinglée par digest (mise à jour par Dependabot) ; utilisateur non root à UID numérique : runAsNonRoot
# refuse un nom d'utilisateur.
FROM docker.io/library/python:3.13.18-slim@sha256:168d3a5d10f2152f8e8d77b6843ac82c22a846cfefeef7afdf9aa630404e82a7
ARG APP_VERSION=inconnue
ENV APP_VERSION=$APP_VERSION \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1
WORKDIR /app
COPY main.py .
USER 10001:10001
EXPOSE 8080
CMD ["python", "main.py"]
