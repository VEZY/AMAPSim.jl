# syntax=docker/dockerfile:1
FROM debian@sha256:7b140f374b289a7c2befc338f42ebe6441b7ea838a042bbd5acbfca6ec875818

# Versions are the amd64 Debian 12 (bookworm) versions resolved on 2026-08-04.
# libxml2 supplies libxml2.so.2, the sole library missing from the mounted OPF
# plugin dependency closure. Python, file, and binutils support the runner and
# the required per-run ELF/provenance inspection.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        binutils=2.40-2 \
        file=1:5.44-3 \
        libxml2=2.9.14+dfsg-1.3~deb12u6 \
        python3=3.11.2-1+b1 \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/amapsim-reference

COPY --chmod=0555 run_case.py compare_runs.py ./

ENV LC_ALL=C.UTF-8 \
    LANG=C.UTF-8 \
    TZ=UTC \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

ENTRYPOINT ["python3", "/opt/amapsim-reference/run_case.py"]
