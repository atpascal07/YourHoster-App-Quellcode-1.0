#!/usr/bin/env ruby
# Adds the home screen widget (WidgetKit extension) and the WidgetBridge plugin to the Xcode project.
# Safe to run again: it only adds what is missing.   gem install xcodeproj && ruby ios/scripts/add-widget.rb
require 'xcodeproj'

root = File.expand_path('../App', __dir__)
project = Xcodeproj::Project.open(File.join(root, 'App.xcodeproj'))
app = project.targets.find { |t| t.name == 'App' } or abort 'App target not found'
app_group = project.main_group.children.find { |g| g.respond_to?(:path) && (g.path == 'App' || g.name == 'App') } || project.main_group

# 1) the plugin + bridge view controller in the app target
%w[WidgetBridgePlugin.swift YHBridgeViewController.swift].each do |f|
  next if app.source_build_phase.files_references.any? { |r| r.path&.end_with?(f) }
  ref = app_group.files.find { |r| r.path == f } || app_group.new_reference(f)
  app.source_build_phase.add_file_reference(ref)
  puts "added #{f} to App"
end

# 2) the widget extension target
widget = project.targets.find { |t| t.name == 'YourHosterWidget' }
unless widget
  deploy = '16.0'
  widget = project.new_target(:app_extension, 'YourHosterWidget', :ios, deploy, nil, :swift)
  group = project.main_group.new_group('YourHosterWidget', 'YourHosterWidget')
  src = group.new_reference('YourHosterWidget.swift')
  widget.source_build_phase.add_file_reference(src)
  assets = group.new_reference('Assets.xcassets')
  widget.resources_build_phase.add_file_reference(assets)
  group.new_reference('Info.plist')
  group.new_reference('YourHosterWidget.entitlements')
  %w[WidgetKit SwiftUI].each { |fw| widget.add_system_framework(fw) }

  app_settings = app.build_configurations.first.build_settings
  widget.build_configurations.each do |c|
    s = c.build_settings
    s['PRODUCT_NAME'] = '$(TARGET_NAME)'
    s['PRODUCT_BUNDLE_IDENTIFIER'] = 'at.yourhoster.app.widget'
    s['INFOPLIST_FILE'] = 'YourHosterWidget/Info.plist'
    s['GENERATE_INFOPLIST_FILE'] = 'NO'
    s['CODE_SIGN_ENTITLEMENTS'] = 'YourHosterWidget/YourHosterWidget.entitlements'
    s['IPHONEOS_DEPLOYMENT_TARGET'] = deploy
    s['SWIFT_VERSION'] = '5.0'
    s['TARGETED_DEVICE_FAMILY'] = '1,2'
    s['SKIP_INSTALL'] = 'YES'
    s['MARKETING_VERSION'] = app_settings['MARKETING_VERSION'] || '1.1'
    s['CURRENT_PROJECT_VERSION'] = app_settings['CURRENT_PROJECT_VERSION'] || '1'
    s['ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME'] = 'AccentColor'
    s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
    s['DEVELOPMENT_TEAM'] = app_settings['DEVELOPMENT_TEAM'] if app_settings['DEVELOPMENT_TEAM']
    s['CODE_SIGN_STYLE'] = app_settings['CODE_SIGN_STYLE'] if app_settings['CODE_SIGN_STYLE']
  end

  # build the widget with the app and put it into the app's PlugIns folder
  app.add_dependency(widget)
  embed = app.copy_files_build_phases.find { |p| p.name == 'Embed Foundation Extensions' } ||
          app.new_copy_files_build_phase('Embed Foundation Extensions')
  embed.symbol_dst_subfolder_spec = :plug_ins
  bf = embed.add_file_reference(widget.product_reference, true)
  bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
  puts 'added YourHosterWidget target'
end

# 3) the app needs its entitlements file (App Group shared with the widget)
app.build_configurations.each do |c|
  c.build_settings['CODE_SIGN_ENTITLEMENTS'] ||= 'App/App.entitlements'
end

project.save
puts 'done'
