#!/usr/bin/env bats

setup() { load "${BATS_TEST_DIRNAME}/test_helper"; }

@test "npm's download cache is not in the image" {
  run sudo ls -A /root/.npm
  assert_failure
}
