FROM swift:6.2.1-noble AS build
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    libsqlite3-dev libcairo2-dev libglib2.0-bin fonts-dejavu-core
WORKDIR /project
COPY Sources Sources
COPY Tests Tests
COPY linux linux
COPY LICENSE .
RUN ./linux/build.sh /output

FROM scratch
COPY --from=build /output/ /
