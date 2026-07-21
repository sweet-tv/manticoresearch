# syntax=docker/dockerfile:1.7

ARG BUILDER_IMAGE=manticoresearch/external_toolchain:clang16_cmake3263
ARG BASE_IMAGE=manticoresearch/manticore:28.4.4

FROM ${BUILDER_IMAGE} AS builder

ARG TARGETPLATFORM
ARG CTEST_CONFIGURATION_TYPE=RelWithDebInfo
ARG CTEST_CMAKE_GENERATOR=Ninja
ARG DISTR=jammy
ARG MANTICORE_VERSION=28.4.4
ARG MCL_LOCAL_RUNTIME=0
ARG BOOST_URL_KEY=boost_nov22
ARG SYSROOT_URL_KEY=sysroot_linux_aaa41
ARG SYSROOT_URL=https://repo.manticoresearch.com/repository/sysroots

ENV CI_PROJECT_DIR=/manticore \
    CI_COMMIT_REF_NAME=sweettv-searchd-runtime \
    CI_SERVER_NAME=github-actions \
    CTEST_CONFIGURATION_TYPE=${CTEST_CONFIGURATION_TYPE} \
    CTEST_CMAKE_GENERATOR=${CTEST_CMAKE_GENERATOR} \
    DISTR=${DISTR} \
    MCL_LOCAL_RUNTIME=${MCL_LOCAL_RUNTIME} \
    SYSROOT_URL=${SYSROOT_URL} \
    boost=${BOOST_URL_KEY} \
    sysroot=${SYSROOT_URL_KEY}

WORKDIR /manticore
COPY . /manticore

RUN --mount=type=cache,target=/cache set -eux; \
    case "${TARGETPLATFORM}" in \
        linux/amd64|"") export arch=x86_64 ;; \
        linux/arm64) export arch=aarch64 ;; \
        *) echo "unsupported TARGETPLATFORM=${TARGETPLATFORM}" >&2; exit 1 ;; \
    esac; \
    if [ -n "${MANTICORE_VERSION}" ]; then \
        sed -i "s/#define VERNUMBERS \".*\"/#define VERNUMBERS \"${MANTICORE_VERSION}\"/" /manticore/src/sphinxversion.h.in; \
    fi; \
    bash /sysroot/root/entry_point.sh; \
    git config --global --add safe.directory /manticore; \
    cmake -S /manticore -B /manticore/build \
        -G "${CTEST_CMAKE_GENERATOR}" \
        -DCMAKE_TOOLCHAIN_FILE=/manticore/dist/build_dockers/cross/linux.cmake \
        -DCMAKE_BUILD_TYPE:STRING="${CTEST_CONFIGURATION_TYPE}" \
        -DPACK=1 \
        -DWITH_ODBC=1 \
        -DWITH_RE2=1 \
        -DWITH_STEMMER=1 \
        -DWITH_POSTGRESQL=1 \
        -DWITH_EXPAT=1 \
        -DBUILD_TESTING=0 \
        -DLIBS_BUNDLE= \
        -DWITH_GALERA=0 \
        -DMCL_LOCAL_RUNTIME="${MCL_LOCAL_RUNTIME}"; \
    cmake --build /manticore/build --target searchd -- -j"$(nproc)"; \
    test -x /manticore/build/src/searchd

FROM ${BASE_IMAGE}

ARG MANTICORE_VERSION=28.4.4
ARG GITHUB_REPOSITORY=sweet-tv/manticoresearch
ARG GITHUB_SHA=unknown

LABEL org.opencontainers.image.source="https://github.com/${GITHUB_REPOSITORY}" \
      org.opencontainers.image.revision="${GITHUB_SHA}" \
      org.opencontainers.image.version="${MANTICORE_VERSION}"

COPY --from=builder /manticore/build/src/searchd /usr/bin/searchd

RUN searchd --version
