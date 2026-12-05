# Image de l'app d'exemple, construite par .github/workflows/livrer.yml pour linux/amd64.
# Image de base épinglée par digest (mise à jour par Dependabot) ; utilisateur non root à UID numérique : runAsNonRoot
# refuse un nom d'utilisateur.
FROM docker.io/library/python:3.15.2-slim@sha256:08a4c22c92b79ec821a7ad49768480039ee5b7accac3955228e75366e30abc8e
ARG APP_VERSION=inconnue
ENV APP_VERSION=$APP_VERSION \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1
WORKDIR /app
COPY main.py .
USER 10001:10001
EXPOSE 8080
CMD ["python", "main.py"]
