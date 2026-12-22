FROM golang:1.27-bookworm@sha256:d4287285014a0f2664e06158c254c19ac707abbdc2120e66cf6a5b6b6d29ed8f AS go_install
RUN go install github.com/bazelbuild/bazelisk@latest

FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd AS mold_install
RUN apt update -y && apt install -y wget
RUN wget https://github.com/rui314/mold/releases/download/v2.41.0/mold-2.41.0-x86_64-linux.tar.gz
RUN tar -xf mold-2.41.0-x86_64-linux.tar.gz

FROM swift:6.4.4@sha256:59c13ac6d7906b5e6ce9a8c2173c561ff8e21b9a0da3273a4953d880b3c89b1e
RUN apt update && apt install -y python3 git
COPY --from=go_install /go/bin/bazelisk /usr/local/bin/bazelisk

COPY --from=mold_install /mold-2.41.0-x86_64-linux/bin /bin
COPY --from=mold_install /mold-2.41.0-x86_64-linux/lib /lib
COPY --from=mold_install /mold-2.41.0-x86_64-linux/libexec /libexec
COPY --from=mold_install /mold-2.41.0-x86_64-linux/share /share
