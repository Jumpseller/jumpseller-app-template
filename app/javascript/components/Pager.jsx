import { Pagination } from "@jumpseller/admin-ui/pagination";
import { showList } from "../lib/list_url";

export default function Pager({ page, hasNextPage }) {
  return (
    <Pagination
      page={page}
      pageCount={hasNextPage ? page + 1 : page}
      onPageChange={(nextPage) => showList({ page: nextPage })}
      previousLabel="Previous"
      nextLabel="Next"
      pageLabel={`Page ${page}`}
    />
  );
}
