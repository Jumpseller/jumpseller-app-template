class CustomersController < ApplicationController
  PER_PAGE = 50

  def index
    page = current_page
    query = search_query
    customers, has_next_page = query ? search_customers(query, page) : list_customers(page)

    render_page("Customers", {
      customers: customers.map { |customer| customer_props(customer) },
      query: query,
      page: page,
      hasNextPage: has_next_page
    })
  end

  private

  def list_customers(page)
    customers = current_store.api.get("customers", page: page, limit: PER_PAGE).map { |item| item.fetch("customer") }
    [ customers, customers.size == PER_PAGE ]
  end

  def search_customers(query, page)
    result = current_store.api.get("customers/search", query: query, page: page, limit: PER_PAGE)
    [ result["customers"] || [], page * PER_PAGE < result["count"].to_i ]
  end

  def customer_props(customer)
    {
      id: customer["id"],
      name: customer["fullname"],
      email: customer["email"],
      status: customer["status"]
    }
  end
end
