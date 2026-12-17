#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint twilio_video.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'twilio_video'
  s.version          = '0.1.0-dev.1'
  s.summary          = 'Flutter plugin for Twilio Programmable Video.'
  s.description      = <<-DESC
A Flutter plugin for Twilio Programmable Video supporting Android, iOS, and Web.
                       DESC
  s.homepage         = 'https://github.com/pranav50102/twilio_video'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'pranav50102' => 'pranavchelluboyina@gmail.com' }
  s.source           = { :path => '.' }
  s.source_files = 'twilio_video/Sources/twilio_video/**/*'
  s.dependency 'Flutter'
  s.dependency 'TwilioVideo', '~> 5.11.3'
  s.platform = :ios, '15.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'

  # If your plugin requires a privacy manifest, for example if it uses any
  # required reason APIs, update the PrivacyInfo.xcprivacy file to describe your
  # plugin's privacy impact, and then uncomment this line. For more information,
  # see https://developer.apple.com/documentation/bundleresources/privacy_manifest_files
  s.resource_bundles = {'twilio_video_privacy' => ['twilio_video/Sources/twilio_video/PrivacyInfo.xcprivacy']}
end
