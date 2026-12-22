FROM flint-services
RUN apt-get update && apt-get install -y --no-install-recommends vnstat && rm -rf /var/lib/apt/lists/*
