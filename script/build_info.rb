require "json"
require "time"

tag = ENV["BUILD_TAG"].to_s.strip
revision = ENV["BUILD_REVISION"]
number = ENV["BUILD_NUMBER"]
abort "Invalid build revision" if revision && !revision.match?(/\A[0-9a-f]{40}\z/)
abort "Invalid build number" if number && !number.match?(/\A\d+\.\d+\z/)

built_at = ENV["BUILD_TIME"] ? Time.iso8601(ENV["BUILD_TIME"]) : Time.now
puts JSON.generate({ tag: (tag unless tag.empty?), revision: revision, built_at: built_at.utc.iso8601, number: number }.compact)
