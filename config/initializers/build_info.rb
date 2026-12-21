path = Rails.public_path.join("build.json")
Rails.application.config.x.build_info = path.file? ? JSON.parse(path.read).freeze : nil
