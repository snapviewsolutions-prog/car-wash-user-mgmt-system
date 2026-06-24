export function formatPaginatedResponse<T>(
  data: T[],
  page: number,
  pageSize: number,
  totalCount: number
) {
  const totalPages = pageSize > 0 ? Math.ceil(totalCount / pageSize) : 0;
  return {
    data,
    page,
    pageSize,
    totalCount,
    totalPages,
  };
}
