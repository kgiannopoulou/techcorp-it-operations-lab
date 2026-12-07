# One-time bootstrap of the TechCorp helpdesk (run inside the Zammad railsserver container):
#   creates the IT Specialist as Admin + Agent, marks setup done, prints an API token
#   for Initialize-TechCorpHelpdesk.ps1. The password comes from the environment and
#   is never stored in this repository.
UserInfo.current_user_id = 1

email = ENV.fetch('TC_ADMIN_EMAIL', 'eren.yeager@techcorp.example')
password = ENV.fetch('TC_ADMIN_PASSWORD')

user = User.find_by(email: email) || User.new(login: email, email: email)
user.firstname = 'Eren'
user.lastname = 'Yeager'
user.password = password
user.active = true
user.roles = Role.where(name: %w[Admin Agent])
user.save!

Setting.set('system_init_done', true)
Setting.set('fqdn', 'localhost:8080')
Setting.set('http_type', 'http')

token = Token.create!(
  action: 'api',
  user_id: user.id,
  name: "techcorp-provisioning-#{Time.zone.now.strftime('%Y%m%d%H%M')}",
  persistent: true,
  preferences: { permission: %w[admin ticket.agent] }
)
puts "TOKEN=#{token.token}"
