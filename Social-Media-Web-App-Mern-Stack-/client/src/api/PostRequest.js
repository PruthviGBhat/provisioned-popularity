import axios from 'axios';

const API = axios.create({ baseURL: 'https://dhc69gus6jcrf.cloudfront.net' });
export const getTimelinePosts = (id) => API.get(`/post/${id}/timeline`);
export const likePost = (id, userId) => API.put(`post/${id}/like_dislike`, { userId: userId })
export const getTrendingPosts = () => API.get('/trending');