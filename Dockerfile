FROM ruby:3.3-bookworm
WORKDIR /workspace
COPY . .
RUN bundle install
CMD ["bundle", "exec", "rake"]
