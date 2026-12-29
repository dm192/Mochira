FROM python:3.12-slim
WORKDIR /srv/community/server
RUN apt-get update && apt-get install -y --no-install-recommends libseccomp2 && rm -rf /var/lib/apt/lists/*
COPY --chown=10001:10001 community/server/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY --chown=10001:10001 motion /srv/motion
COPY --chown=10001:10001 community/server/*.py ./
COPY --chown=10001:10001 community/server/store ./store
RUN mkdir media && chown 10001 media
ENV HOME=/tmp
USER 10001
CMD ["gunicorn","--bind","0.0.0.0:8000","app:application"]
