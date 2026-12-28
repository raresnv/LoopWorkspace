# Read-only: never uploads, expires a build, changes testers or submits review.
require "spaceship"

app_version = ENV.fetch("TARGET_APP_VERSION")
build_number = ENV.fetch("TARGET_BUILD_NUMBER")
abort "Invalid app version" unless /\A\d+(?:\.\d+){1,2}\z/.match?(app_version)
abort "Invalid build number" unless /\A\d+\z/.match?(build_number)
Spaceship::ConnectAPI.token = Spaceship::ConnectAPI::Token.create(
  key_id: ENV.fetch("FASTLANE_KEY_ID"),
  issuer_id: ENV.fetch("FASTLANE_ISSUER_ID"),
  key: ENV.fetch("FASTLANE_KEY")
)
includes = "app,buildBetaDetail,preReleaseVersion,betaAppReviewSubmission"
builds = Spaceship::ConnectAPI::Build.all(app_id: "6807124662",
  version: app_version, includes: includes)
latest = builds.max_by { |candidate| candidate.version.to_i }
puts "Latest Loop #{app_version} build: #{latest.version} processing=#{latest.processing_state}" if latest
build = builds.find { |candidate| candidate.version == build_number }
abort "Requested uploaded build was not found" unless build
puts "Loop #{build.app_version} (#{build.version}) id=#{build.id} processing=#{build.processing_state}"
puts "Internal=#{build.build_beta_detail&.internal_build_state}; external=#{build.build_beta_detail&.external_build_state}"
abort "Build is not valid or is expired" unless build.processing_state == "VALID" && !build.expired
ready = %w[READY_FOR_BETA_TESTING IN_BETA_TESTING].include?(build.build_beta_detail&.internal_build_state)
abort "Build is not ready for internal testing" unless ready
internal_groups, external_groups = build.app.get_beta_groups.partition(&:is_internal_group)
external_groups.select { |group| group.name == "External Testers" }.each do |group|
  contains_build = group.fetch_builds.any? { |candidate| candidate.id == build.id }
  puts "External group #{group.name.inspect}: contains_build=#{contains_build}"
end
accessible_groups = internal_groups.select do |group|
  contains_build = group.fetch_builds.any? { |candidate| candidate.id == build.id }
  puts "Internal group #{group.name.inspect}: contains_build=#{contains_build}; all_builds=#{group.has_access_to_all_builds}"
  contains_build
end
builds.each do |candidate|
  review = candidate.beta_app_review_submission&.beta_review_state
  puts "Existing beta review: #{candidate.app_version} (#{candidate.version}) state=#{review}" if %w[WAITING_FOR_REVIEW IN_REVIEW].include?(review)
end
abort "No existing internal group exposes this build" if accessible_groups.empty?
puts "VERIFIED: Loop #{build.app_version} (#{build.version}) is available to existing internal TestFlight groups."
