# Imagem de DESENVOLVIMENTO do Órbita Gateway (código montado por volume no docker-compose).
ARG RUBY_VERSION=4.0.10
FROM ruby:${RUBY_VERSION}-slim

RUN apt-get update -qq && \
    apt-get install -y --no-install-recommends build-essential libpq-dev libyaml-dev git curl postgresql-client && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /app
ENV LANG=C.UTF-8 \
    BUNDLE_PATH=/usr/local/bundle \
    BOOTSNAP_CACHE_DIR=/usr/local/bundle/_bootsnap

COPY Gemfile Gemfile.lock .ruby-version ./
RUN bundle install

COPY . .

EXPOSE 3000
ENTRYPOINT ["bin/docker-entrypoint"]
CMD ["bin/rails", "server", "-b", "0.0.0.0", "-p", "3000"]
