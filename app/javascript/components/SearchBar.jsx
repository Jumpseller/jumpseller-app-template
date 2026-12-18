import { useState } from "react";
import { Button } from "@jumpseller/admin-ui/button";
import { ClearFiltersButton } from "@jumpseller/admin-ui/clear-filters-button";
import { Input } from "@jumpseller/admin-ui/input";
import { showList } from "../lib/list_url";

export default function SearchBar({ query, label, placeholder, minLength, children }) {
  const [text, setText] = useState(query ?? "");

  const search = (event) => {
    event.preventDefault();
    showList({ query: text.trim(), page: null });
  };

  return (
    <form className="search-bar" role="search" onSubmit={search}>
      <Input
        type="search"
        aria-label={label}
        placeholder={placeholder}
        minLength={minLength}
        maxLength={100}
        value={text}
        onChange={(event) => setText(event.target.value)}
      />
      <Button type="submit" variant="outline">
        Search
      </Button>
      {children}
      {query && (
        <ClearFiltersButton onClick={() => showList({ query: null, page: null })}>
          Clear search
        </ClearFiltersButton>
      )}
    </form>
  );
}
