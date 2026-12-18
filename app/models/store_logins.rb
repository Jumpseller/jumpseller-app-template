class StoreLogins
  SESSION_KEY = :store_logins
  LIFETIME = 1.hour
  LIMIT = 10

  def initialize(session)
    @session = session
  end

  def logged_in_at(store_id)
    timestamp, _installation_id = active[store_id.to_s]
    Time.zone.at(timestamp) if timestamp
  end

  def installation_id(store_id)
    _timestamp, installation_id = active[store_id.to_s]
    installation_id
  end

  def add(store)
    store_id = store.jumpseller_store_id.to_s
    write(active.except(store_id).merge(store_id => [ Time.current.to_i, store.installation_id ]).to_a.last(LIMIT).to_h)
  end

  def remove(store_id)
    write(active.except(store_id.to_s))
  end

  private

  def active
    @session[SESSION_KEY].to_h.select { |_store_id, login| login.is_a?(Array) && login.first.to_i > LIFETIME.ago.to_i && login.last.present? }
  end

  def write(logins)
    @session[SESSION_KEY] = logins
  end
end
