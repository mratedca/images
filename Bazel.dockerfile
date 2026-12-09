FROM golang:1.27-bookworm@sha256:ce59b41415e2524ae99926fe1f37ce48ba8c194dcbd2a56a65436cdcefa2bd34 AS go_install
RUN go install github.com/bazelbuild/bazelisk@latest

FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd AS mold_install
RUN apt update -y && apt install -y wget
RUN wget https://github.com/rui314/mold/releases/download/v2.41.0/mold-2.41.0-x86_64-linux.tar.gz
RUN tar -xf mold-2.41.0-x86_64-linux.tar.gz

FROM swift:6.4.3@sha256:10df901a5bd38aaffcf9e321bf7370b7cba12dc1d7c4e878bc79f3b074b79ca7
RUN apt update && apt install -y python3 git
COPY --from=go_install /go/bin/bazelisk /usr/local/bin/bazelisk

COPY --from=mold_install /mold-2.41.0-x86_64-linux/bin /bin
COPY --from=mold_install /mold-2.41.0-x86_64-linux/lib /lib
COPY --from=mold_install /mold-2.41.0-x86_64-linux/libexec /libexec
COPY --from=mold_install /mold-2.41.0-x86_64-linux/share /share
