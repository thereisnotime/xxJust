FROM docker.io/library/alpine:3.24

LABEL org.opencontainers.image.title="xxjust-test"

RUN adduser -D -u 10001 app
COPY --chown=10001:10001 --chmod=0755 hello.sh /usr/local/bin/hello
USER 10001
CMD ["hello"]
