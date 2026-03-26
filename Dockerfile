FROM debian:bullseye AS builder

RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc \
    make \
    git \
    wget \
    xz-utils \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Download musl cross-compiler for aarch64
ARG MUSL_CROSS_URL=https://musl.cc/aarch64-linux-musl-cross.tgz
RUN wget -q "${MUSL_CROSS_URL}" -O /tmp/musl-cross.tgz \
    && tar xf /tmp/musl-cross.tgz -C /opt \
    && rm /tmp/musl-cross.tgz
ENV PATH="/opt/aarch64-linux-musl-cross/bin:${PATH}"

WORKDIR /build

# Clone and build awg-proxy
RUN git clone --depth 1 https://github.com/timbrs/amneziawg-mikrotik-c.git

WORKDIR /build/amneziawg-mikrotik-c
RUN make CC=aarch64-linux-musl-gcc \
    CFLAGS="-D_GNU_SOURCE -O2 -static -flto -ffunction-sections -fdata-sections" \
    LDFLAGS="-static -Wl,--gc-sections" \
    build

RUN mkdir -p /build/output && find /build -name awg-proxy -type f && cp $(find /build -name awg-proxy -type f | head -1) /build/output/

FROM scratch
COPY --from=builder /build/output/awg-proxy /awg-proxy
