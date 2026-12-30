FROM docker.io/library/alpine:edge
RUN apk add --no-cache clang lld llvm make flex bison bc perl openssl-dev elfutils-dev linux-headers python3 musl-dev gcc bash findutils diffutils kmod
