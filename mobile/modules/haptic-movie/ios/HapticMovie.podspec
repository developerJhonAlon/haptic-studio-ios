Pod::Spec.new do |s|
  s.name = 'HapticMovie'
  s.version = '0.1.0'
  s.summary = 'Local video and Core Haptics playback for Haptic Studio'
  s.description = 'Plays the desktop editor project using AVPlayer and Core Haptics.'
  s.author = 'Haptic Studio'
  s.homepage = 'https://localhost'
  s.license = { :type => 'Proprietary' }
  s.platforms = { :ios => '16.0' }
  s.swift_version = '5.9'
  s.source = { :git => '' }
  s.static_framework = true
  s.dependency 'ExpoModulesCore'
  s.frameworks = 'AVKit', 'CoreHaptics'
  s.source_files = '**/*.{h,m,mm,swift}'
end
