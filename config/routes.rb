Rails.application.routes.draw do
  post "/whatsapp/webhook", to: "whatsapp#webhook", as: :whatsapp_webhook
  post "/whatsapp/send", to: "whatsapp#send_message", as: :whatsapp_send

  root "home#index"
end