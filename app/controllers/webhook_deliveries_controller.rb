class WebhookDeliveriesController < ApplicationController
  def show
    delivery = current_store.webhook_deliveries.find(params[:id])

    render json: { payload: delivery.payload, error: delivery.error }
  end
end
